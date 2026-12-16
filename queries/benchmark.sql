-- Run on a disposable seeded development database. Roll back the temporary DDL.
BEGIN;
ANALYZE order_items;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM order_items
WHERE vendor_id = (SELECT id FROM vendors LIMIT 1);
DROP INDEX idx_order_items_vendor;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM order_items
WHERE vendor_id = (SELECT id FROM vendors LIMIT 1);
ROLLBACK;
