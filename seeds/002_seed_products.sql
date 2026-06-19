-- 002_seed_products.sql
-- Generates 1,000 products, cycled across all 5 vendors and 4 leaf categories

WITH vendor_list AS (
    SELECT id AS vendor_id, ROW_NUMBER() OVER (ORDER BY store_name) AS rn
    FROM vendors
),
category_list AS (
    SELECT id AS category_id, ROW_NUMBER() OVER (ORDER BY name) AS rn
    FROM categories
    WHERE parent_id IS NOT NULL   -- only leaf categories: Phones, Laptops, Men's, Women's
)
INSERT INTO products (vendor_id, category_id, sku, name, slug, description, price, stock_quantity, status)
SELECT
    vl.vendor_id,
    cl.category_id,
    'SKU-' || LPAD(n::text, 5, '0'),
    'Product ' || n,
    'product-' || n,
    'Auto-generated test product number ' || n,
    ROUND((RANDOM() * 490 + 10)::numeric, 2),     -- price: $10.00 – $500.00
    FLOOR(RANDOM() * 100)::int,                    -- stock: 0 – 99
    CASE WHEN RANDOM() < 0.9 THEN 'active' ELSE 'inactive' END
FROM generate_series(1, 1000) AS n
JOIN vendor_list vl ON vl.rn = ((n - 1) % (SELECT COUNT(*) FROM vendor_list)) + 1
JOIN category_list cl ON cl.rn = ((n - 1) % (SELECT COUNT(*) FROM category_list)) + 1;