-- 003_seed_orders.sql (corrected)
-- 500 order shells — random value generated directly in the row source, not via LATERAL

WITH buyer_list AS (
    SELECT id AS user_id, ROW_NUMBER() OVER (ORDER BY email) AS rn
    FROM users WHERE role = 'buyer'
),
order_seed AS MATERIALIZED (
    -- RANDOM() here is guaranteed to fire once per row of generate_series —
    -- this is the row source itself, not a subquery being joined in.
    SELECT n, FLOOR(RANDOM() * 100) AS r
    FROM generate_series(1, 500) AS n
)
INSERT INTO orders (order_number, user_id, status, subtotal, shipping_cost, total_amount, shipping_address)
SELECT
    'NXM-2026-' || LPAD(os.n::text, 5, '0'),
    bl.user_id,
    CASE
        WHEN os.r < 40 THEN 'delivered'
        WHEN os.r < 60 THEN 'shipped'
        WHEN os.r < 75 THEN 'confirmed'
        WHEN os.r < 90 THEN 'pending'
        WHEN os.r < 97 THEN 'cancelled'
        ELSE 'refunded'
    END,
    0,
    60.00,
    0,
    CASE (os.n - 1) % 5
        WHEN 0 THEN '{"city": "Dhaka", "country": "Bangladesh", "street": "Road 12, Dhanmondi", "postal_code": "1209"}'::jsonb
        WHEN 1 THEN '{"city": "Chittagong", "country": "Bangladesh", "street": "GEC Circle", "postal_code": "4000"}'::jsonb
        WHEN 2 THEN '{"city": "Comilla", "country": "Bangladesh", "street": "Kandirpar", "postal_code": "3500"}'::jsonb
        WHEN 3 THEN '{"city": "Sylhet", "country": "Bangladesh", "street": "Zindabazar", "postal_code": "3100"}'::jsonb
        WHEN 4 THEN '{"city": "Khulna", "country": "Bangladesh", "street": "Shibbari More", "postal_code": "9000"}'::jsonb
    END
FROM order_seed os
JOIN buyer_list bl ON bl.rn = ((os.n - 1) % (SELECT COUNT(*) FROM buyer_list)) + 1;