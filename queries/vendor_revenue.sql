-- Vendor revenue report — total sales, commission owed, and payout per vendor.
-- Excludes cancelled/refunded orders since that money was never actually collected.
SELECT
    v.store_name,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    SUM(oi.quantity) AS total_units_sold,
    SUM(oi.line_total) AS gross_revenue,
    ROUND(SUM(oi.line_total) * (v.commission_rate / 100), 2) AS platform_commission,
    ROUND(SUM(oi.line_total) * (1 - v.commission_rate / 100), 2) AS vendor_payout
FROM order_items oi
JOIN vendors v ON v.id = oi.vendor_id
JOIN orders o ON o.id = oi.order_id
WHERE o.status NOT IN ('cancelled', 'refunded')
GROUP BY v.id, v.store_name, v.commission_rate
ORDER BY gross_revenue DESC;