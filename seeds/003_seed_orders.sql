-- 003_seed_orders.sql
-- 500 realistic order shells: NXM-2026-00001..00500.
-- Status distribution and order ages are deterministic md5() hashes, with every
-- status paired to a plausible age (recent pending/shipped orders, older
-- delivered/refunded ones). Buyer weights are intentionally uneven so the
-- orders.user_id index has both selective (buyer10) and broad (buyer1) cases.
--
-- subtotal / total_amount are filled with real sums by 005_update_order_totals.
-- Shipping fee matches the default identity.settings.shipping value (5.00).

WITH raw AS MATERIALIZED (
    SELECT n,
           (('x' || substr(md5('order-status:' || n), 1, 7))::bit(28)::int) % 100 AS r_status,
           (('x' || substr(md5('order-age:' || n), 1, 7))::bit(28)::int) % 10000 AS r_age,
           (('x' || substr(md5('order-hour:' || n), 1, 7))::bit(28)::int) % 24 AS r_hour,
           (('x' || substr(md5('order-buyer:' || n), 1, 7))::bit(28)::int) % 100 AS r_buyer,
           (('x' || substr(md5('order-street:' || n), 1, 7))::bit(28)::int) AS r_street,
           (('x' || substr(md5('order-phone:' || n), 1, 7))::bit(28)::int) AS r_phone
    FROM generate_series(1, 500) AS n
),
classified AS MATERIALIZED (
    SELECT r.*,
           CASE
               WHEN r.r_status < 62 THEN 'delivered'
               WHEN r.r_status < 70 THEN 'shipped'
               WHEN r.r_status < 76 THEN 'confirmed'
               WHEN r.r_status < 81 THEN 'pending'
               WHEN r.r_status < 92 THEN 'cancelled'
               ELSE 'refunded'
           END AS status
    FROM raw r
),
aged AS MATERIALIZED (
    SELECT c.*,
           CASE c.status
               WHEN 'delivered' THEN 25 + (c.r_age % 155)   -- 25..179 days ago
               WHEN 'shipped'   THEN 3 + (c.r_age % 8)      -- 3..10 days ago
               WHEN 'confirmed' THEN c.r_age % 5            -- 0..4 days ago
               WHEN 'pending'   THEN c.r_age % 2            -- 0..1 day ago
               WHEN 'cancelled' THEN 2 + (c.r_age % 58)     -- 2..59 days ago
               WHEN 'refunded'  THEN 12 + (c.r_age % 100)   -- 12..111 days ago
           END AS age_days
    FROM classified c
),
buyer_weights(k, upper_bound) AS (
    VALUES (1, 21), (2, 37), (3, 51), (4, 63), (5, 73),
           (6, 81), (7, 88), (8, 93), (9, 97), (10, 100)
)
INSERT INTO orders (order_number, user_id, status, subtotal, shipping_cost, total_amount, shipping_address, created_at)
SELECT
    'NXM-2026-' || LPAD(a.n::text, 5, '0'),
    buyer.id,
    a.status,
    0,
    5.00,
    0,
    CASE a.n % 5
        WHEN 1 THEN jsonb_build_object(
            'street', 'House ' || (10 + a.r_street % 90) || ', Road ' || (1 + a.r_street % 15) || ', Dhanmondi',
            'city', 'Dhaka', 'country', 'Bangladesh', 'postal_code', '1209',
            'phone', '+88017' || LPAD((a.r_phone % 100000000)::text, 8, '0'))
        WHEN 2 THEN jsonb_build_object(
            'street', 'House ' || (10 + a.r_street % 90) || ', GEC Circle',
            'city', 'Chittagong', 'country', 'Bangladesh', 'postal_code', '4000',
            'phone', '+88018' || LPAD((a.r_phone % 100000000)::text, 8, '0'))
        WHEN 3 THEN jsonb_build_object(
            'street', 'House ' || (10 + a.r_street % 90) || ', Kandirpar',
            'city', 'Comilla', 'country', 'Bangladesh', 'postal_code', '3500',
            'phone', '+88019' || LPAD((a.r_phone % 100000000)::text, 8, '0'))
        WHEN 4 THEN jsonb_build_object(
            'street', 'House ' || (10 + a.r_street % 90) || ', Zindabazar',
            'city', 'Sylhet', 'country', 'Bangladesh', 'postal_code', '3100',
            'phone', '+88016' || LPAD((a.r_phone % 100000000)::text, 8, '0'))
        ELSE jsonb_build_object(
            'street', 'House ' || (10 + a.r_street % 90) || ', Shibbari More',
            'city', 'Khulna', 'country', 'Bangladesh', 'postal_code', '9000',
            'phone', '+88015' || LPAD((a.r_phone % 100000000)::text, 8, '0'))
    END,
    date_trunc('hour', LOCALTIMESTAMP)
        - make_interval(days => a.age_days, hours => a.r_hour)
FROM aged a
JOIN LATERAL (
    SELECT k FROM buyer_weights WHERE a.r_buyer < upper_bound ORDER BY upper_bound LIMIT 1
) bw ON TRUE
JOIN users buyer ON buyer.email = 'buyer' || bw.k || '@nexamart.com';
