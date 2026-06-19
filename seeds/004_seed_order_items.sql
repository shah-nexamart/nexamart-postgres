-- 004_seed_order_items.sql
-- 1-3 line items per order, with price/name snapshotted from products at insert time

WITH order_numbers AS MATERIALIZED (
    SELECT id AS order_id
    FROM orders
    WHERE order_number LIKE 'NXM-2026-%'
),
item_counts AS MATERIALIZED (
    SELECT order_id, (1 + FLOOR(RANDOM() * 3))::int AS item_count
    FROM order_numbers
),
expanded AS MATERIALIZED (
    SELECT
        ic.order_id,
        (1 + FLOOR(RANDOM() * 1000))::int AS product_n,
        (1 + FLOOR(RANDOM() * 3))::int AS quantity
    FROM item_counts ic
    CROSS JOIN LATERAL generate_series(1, ic.item_count) AS gs(item_num)
)
INSERT INTO order_items (order_id, product_id, vendor_id, product_name, unit_price, quantity, line_total)
SELECT
    e.order_id,
    p.id,
    p.vendor_id,
    p.name,
    p.price,        -- snapshot: today's price becomes the permanent order record
    e.quantity,
    p.price * e.quantity
FROM expanded e
JOIN products p ON p.sku = 'SKU-' || LPAD(e.product_n::text, 5, '0');