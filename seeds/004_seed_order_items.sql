-- 004_seed_order_items.sql
-- 1-3 line items per order, with product name/price snapshotted at insert time.
-- Product picks use a coprime stride over SKU-00001..01000 so the three line
-- items of one order are always distinct products. Shipping timestamps are set
-- only for orders that have actually shipped (shipped, delivered, refunded).

WITH order_seed AS MATERIALIZED (
    SELECT o.id AS order_id, o.status, o.created_at, right(o.order_number, 5)::int AS n
    FROM orders o
    WHERE o.order_number LIKE 'NXM-2026-%'
),
counts AS MATERIALIZED (
    SELECT os.*,
           (('x' || substr(md5('item-count:' || os.n), 1, 7))::bit(28)::int) % 100 AS r_count,
           (('x' || substr(md5('item-start:' || os.n), 1, 7))::bit(28)::int) % 1000 AS r_start,
           (('x' || substr(md5('item-step:' || os.n), 1, 7))::bit(28)::int) % 7 AS r_step,
           (('x' || substr(md5('item-ship:' || os.n), 1, 7))::bit(28)::int) AS r_ship
    FROM order_seed os
),
expanded AS MATERIALIZED (
    SELECT c.*,
           it.item_no,
           1 + ((c.r_start + it.item_no * (ARRAY[173, 271, 389, 457, 613, 719, 823])[c.r_step + 1]) % 1000) AS product_n,
           (('x' || substr(md5('item-qty:' || c.n || ':' || it.item_no), 1, 7))::bit(28)::int) % 10 AS r_qty
    FROM counts c
    CROSS JOIN LATERAL generate_series(
        0,
        CASE WHEN c.r_count < 40 THEN 0 WHEN c.r_count < 75 THEN 1 ELSE 2 END
    ) AS it(item_no)
),
priced AS (
    SELECT e.order_id, e.status, e.created_at, e.item_no, e.r_ship,
           p.id AS product_id, p.vendor_id, p.name AS product_name, p.price AS unit_price,
           CASE WHEN p.price >= 500 THEN 1
                WHEN e.r_qty < 6 THEN 1
                WHEN e.r_qty < 9 THEN 2
                ELSE 3 END AS quantity
    FROM expanded e
    JOIN products p ON p.sku = 'SKU-' || LPAD(e.product_n::text, 5, '0')
)
INSERT INTO order_items (order_id, product_id, vendor_id, product_name, unit_price, quantity, line_total, created_at, shipped_at)
SELECT order_id, product_id, vendor_id, product_name, unit_price, quantity,
       unit_price * quantity,
       created_at + make_interval(mins => item_no * 2),
       CASE WHEN status IN ('delivered', 'shipped', 'refunded')
            THEN (created_at + make_interval(days => 1 + (r_ship % 2), hours => 4 + (r_ship % 12)))::timestamptz
       END
FROM priced;
