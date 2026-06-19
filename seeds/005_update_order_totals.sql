-- 005_update_order_totals.sql
-- Replaces placeholder totals with real sums calculated from order_items

UPDATE orders o
SET subtotal = agg.subtotal,
    total_amount = agg.subtotal + o.shipping_cost
FROM (
    SELECT order_id, SUM(line_total) AS subtotal
    FROM order_items
    GROUP BY order_id
) agg
WHERE o.id = agg.order_id
AND o.order_number LIKE 'NXM-2026-%';