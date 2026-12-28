-- benchmark.sql
-- Repeatable index benchmark for the seeded NexaMart PostgreSQL database.
--
-- Run with:
--   psql -U postgres -d nexamart -v ON_ERROR_STOP=1 -f postgres/queries/benchmark.sql
--
-- Everything happens inside one transaction and ends with ROLLBACK, so the
-- DROP/CREATE INDEX statements and the temporary results table never persist.
--
-- Method (per index):
--   1. Drop the target index inside the transaction and ANALYZE the table.
--   2. Run 5 warm-up executions, then 50 timed executions of the query with
--      clock_timestamp(). The query is run through PL/pgSQL EXECUTE so it is
--      planned fresh for the current index state on every call.
--   3. Recreate the exact original index definition, ANALYZE again, and repeat
--      the warm-up + timed loop.
--   4. Store both totals in a TEMP table; the final SELECT reports average
--      milliseconds per iteration and round(without / with, 2) AS speedup.
--
-- Dataset from the demo seeds: 1000 products, 500 orders, 941 order_items,
-- 500 payments, 220 reviews (see docs/postgres-benchmark.md for full numbers
-- and a place to paste results from a real PostgreSQL run).
--
-- Note: several queries include the partial-index predicate (deleted_at IS NULL)
-- so the planner is allowed to use the partial index. This runs as the table
-- owner (normally postgres), so RLS is bypassed; it measures raw index access
-- paths on a small demo dataset, where the planner may still prefer a sequential
-- scan for low-selectivity predicates.

\echo '== NexaMart PostgreSQL index benchmark: WITHOUT index vs WITH index =='
\echo '== Repeatable: all DDL and timings are rolled back at the end. =='

BEGIN;

CREATE TEMP TABLE benchmark_results (
    query_name        text    NOT NULL,
    table_name        text    NOT NULL,
    index_name        text    NOT NULL,
    index_definition  text    NOT NULL,
    iterations        integer NOT NULL,
    without_total_ms  numeric NOT NULL,
    with_total_ms     numeric NOT NULL
) ON COMMIT DROP;

DO $benchmark$
DECLARE
    -- Workload constants. Raise iterations for tighter averages on real hardware.
    c_warmup     constant integer := 5;
    c_iterations constant integer := 50;

    -- Representative lookup values resolved from the seeded data so the script
    -- never depends on random gen_random_uuid() vendor/order/product ids.
    -- Buyer 10 is the most selective seeded buyer (14 of 500 orders; buyer 1
    -- has 92). A selective buyer makes the user_id index worth measuring.
    v_buyer             constant uuid := '33333333-3333-3333-3333-000000000010';
    v_vendor_products   uuid;
    v_vendor_items      uuid;
    v_category          uuid;
    v_product           uuid;
    v_review_product    uuid;
    v_order_with_items  uuid;
    v_payment_order     uuid;
    v_cutoff            timestamptz;
    v_sql               text;

    -- Parallel arrays describing the benchmark cases.
    v_names       text[];
    v_tables      text[];
    v_indexes     text[];
    v_creates     text[];
    v_queries     text[];

    v_i           integer;
    v_j           integer;
    v_start       timestamptz;
    v_without_ms  numeric;
    v_with_ms     numeric;
    v_idx         integer;
BEGIN
    -- Pick selective anchors from the demo data. The vendor with the fewest
    -- products/order items and the smallest leaf category make the indexed
    -- predicates as selectable as the seed allows.
    SELECT p.vendor_id INTO STRICT v_vendor_products
      FROM catalog.products p
     WHERE p.deleted_at IS NULL
     GROUP BY p.vendor_id
     ORDER BY count(*) ASC, p.vendor_id
     LIMIT 1;

    SELECT oi.vendor_id INTO STRICT v_vendor_items
      FROM sales.order_items oi
     GROUP BY oi.vendor_id
     ORDER BY count(*) ASC, oi.vendor_id
     LIMIT 1;

    SELECT p.category_id INTO STRICT v_category
      FROM catalog.products p
     WHERE p.deleted_at IS NULL AND p.category_id IS NOT NULL
     GROUP BY p.category_id
     ORDER BY count(*) ASC, p.category_id
     LIMIT 1;

    -- A product with reviews for the reviews_product lookup (3 rows in the seed).
    SELECT r.product_id INTO STRICT v_review_product
      FROM catalog.reviews r
     WHERE r.deleted_at IS NULL
     GROUP BY r.product_id
     ORDER BY count(*) DESC, r.product_id
     LIMIT 1;

    -- An order with the most line items (3 rows in the seed).
    SELECT oi.order_id INTO STRICT v_order_with_items
      FROM sales.order_items oi
     GROUP BY oi.order_id
     ORDER BY count(*) DESC, oi.order_id
     LIMIT 1;

    -- A payment row whose order_id we can look up through idx_payments_order.
    SELECT p.order_id INTO STRICT v_payment_order
      FROM sales.payments p
     WHERE p.status = 'failed'
     ORDER BY p.order_id
     LIMIT 1;

    -- The most recent 7 days of orders (a date-range dashboard query).
    SELECT max(o.created_at) - interval '7 days' INTO v_cutoff
      FROM sales.orders o
     WHERE o.deleted_at IS NULL;

    v_names := ARRAY[
        'orders_user',
        'orders_status',
        'orders_created',
        'order_items_vendor',
        'order_items_order',
        'products_vendor',
        'products_status',
        'products_slug',
        'products_category',
        'payments_status',
        'payments_order',
        'reviews_product'
    ];

    v_tables := ARRAY[
        'sales.orders',
        'sales.orders',
        'sales.orders',
        'sales.order_items',
        'sales.order_items',
        'catalog.products',
        'catalog.products',
        'catalog.products',
        'catalog.products',
        'sales.payments',
        'sales.payments',
        'catalog.reviews'
    ];

    v_indexes := ARRAY[
        'sales.idx_orders_user',
        'sales.idx_orders_status',
        'sales.idx_orders_created',
        'sales.idx_order_items_vendor',
        'sales.idx_order_items_order',
        'catalog.idx_products_vendor',
        'catalog.idx_products_status',
        'catalog.idx_products_slug',
        'catalog.idx_products_category',
        'sales.idx_payments_status',
        'sales.idx_payments_order',
        'catalog.idx_reviews_product'
    ];

    -- Exact original definitions from postgres/migrations (including partial predicates).
    v_creates := ARRAY[
        'CREATE INDEX idx_orders_user ON sales.orders USING btree (user_id) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_orders_status ON sales.orders USING btree (status) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_orders_created ON sales.orders USING btree (created_at) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_order_items_vendor ON sales.order_items USING btree (vendor_id)',
        'CREATE INDEX idx_order_items_order ON sales.order_items USING btree (order_id)',
        'CREATE INDEX idx_products_vendor ON catalog.products USING btree (vendor_id) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_products_status ON catalog.products USING btree (status) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_products_slug ON catalog.products USING btree (slug) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_products_category ON catalog.products USING btree (category_id) WHERE (deleted_at IS NULL)',
        'CREATE INDEX idx_payments_status ON sales.payments USING btree (status)',
        'CREATE INDEX idx_payments_order ON sales.payments USING btree (order_id)',
        'CREATE INDEX idx_reviews_product ON catalog.reviews USING btree (product_id) WHERE (deleted_at IS NULL)'
    ];

    v_queries := ARRAY[
        format(
            'SELECT count(*) FROM sales.orders WHERE user_id = %L AND deleted_at IS NULL',
            v_buyer
        ),
        'SELECT count(*) FROM sales.orders WHERE status = ''pending'' AND deleted_at IS NULL',
        format(
            'SELECT count(*) FROM sales.orders WHERE created_at >= %L AND deleted_at IS NULL',
            v_cutoff
        ),
        format(
            'SELECT count(*) FROM sales.order_items WHERE vendor_id = %L',
            v_vendor_items
        ),
        format(
            'SELECT id, product_name, unit_price, quantity, line_total, shipped_at FROM sales.order_items WHERE order_id = %L',
            v_order_with_items
        ),
        format(
            'SELECT count(*) FROM catalog.products WHERE vendor_id = %L AND deleted_at IS NULL',
            v_vendor_products
        ),
        'SELECT count(*) FROM catalog.products WHERE status = ''inactive'' AND deleted_at IS NULL',
        'SELECT id, name, price, stock_quantity, status FROM catalog.products WHERE slug = ''product-1'' AND deleted_at IS NULL',
        format(
            'SELECT count(*) FROM catalog.products WHERE category_id = %L AND deleted_at IS NULL',
            v_category
        ),
        'SELECT count(*) FROM sales.payments WHERE status = ''failed''',
        format(
            'SELECT id, amount, payment_method, status FROM sales.payments WHERE order_id = %L',
            v_payment_order
        ),
        format(
            'SELECT id, rating, comment, verified_purchase FROM catalog.reviews WHERE product_id = %L AND deleted_at IS NULL',
            v_review_product
        )
    ];

    -- Baseline statistics once; each phase re-ANALYZEs its table after DDL.
    ANALYZE sales.orders;
    ANALYZE sales.order_items;
    ANALYZE catalog.products;
    ANALYZE sales.payments;
    ANALYZE catalog.reviews;

    FOR v_i IN 1..array_length(v_names, 1) LOOP
        v_idx := v_i;

        -- ---------- WITHOUT this index ----------
        EXECUTE format('DROP INDEX %s', v_indexes[v_idx]);
        EXECUTE format('ANALYZE %s', v_tables[v_idx]);

        FOR v_j IN 1..c_warmup LOOP
            EXECUTE v_queries[v_idx];
        END LOOP;

        v_start := clock_timestamp();
        FOR v_j IN 1..c_iterations LOOP
            EXECUTE v_queries[v_idx];
        END LOOP;
        v_without_ms := round(
            (EXTRACT(EPOCH FROM (clock_timestamp() - v_start)) * 1000.0)::numeric,
            3
        );

        -- ---------- WITH this index (exact original definition) ----------
        EXECUTE v_creates[v_idx];
        EXECUTE format('ANALYZE %s', v_tables[v_idx]);

        FOR v_j IN 1..c_warmup LOOP
            EXECUTE v_queries[v_idx];
        END LOOP;

        v_start := clock_timestamp();
        FOR v_j IN 1..c_iterations LOOP
            EXECUTE v_queries[v_idx];
        END LOOP;
        v_with_ms := round(
            (EXTRACT(EPOCH FROM (clock_timestamp() - v_start)) * 1000.0)::numeric,
            3
        );

        INSERT INTO benchmark_results (
            query_name, table_name, index_name, index_definition,
            iterations, without_total_ms, with_total_ms
        ) VALUES (
            v_names[v_idx],
            v_tables[v_idx],
            v_indexes[v_idx],
            v_creates[v_idx],
            c_iterations,
            v_without_ms,
            v_with_ms
        );

        RAISE NOTICE 'benchmarked %: without=% ms total, with=% ms total (% iterations)',
            v_names[v_idx], v_without_ms, v_with_ms, c_iterations;
    END LOOP;

    RAISE NOTICE 'benchmark finished: % cases, % warm-up + % timed iterations each; rolling back',
        array_length(v_names, 1), c_warmup, c_iterations;
END
$benchmark$;

\echo '== Results: average ms per query iteration (WITHOUT index vs WITH index) =='

SELECT
    query_name,
    table_name,
    index_name,
    iterations,
    round(without_total_ms / iterations, 3) AS without_index_ms,
    round(with_total_ms / iterations, 3)    AS with_index_ms,
    round(without_total_ms / NULLIF(with_total_ms, 0), 2) AS speedup
FROM benchmark_results
ORDER BY query_name;

\echo '== Rolling back benchmark DDL, ANALYZE changes and temporary results =='

ROLLBACK;
