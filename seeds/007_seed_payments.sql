-- 007_seed_payments.sql
-- One payment attempt per seeded order (500 rows), with amount equal to the
-- order total. Payment method, gateway reference and status follow the order
-- status: delivered orders are completed, shipped/confirmed prepaid orders are
-- captured while COD is still pending, cancelled COD payments failed, cancelled
-- prepaid orders and refunded orders are refunded.

WITH order_payments AS MATERIALIZED (
    SELECT o.id AS order_id, o.status, o.created_at, o.total_amount,
           right(o.order_number, 5)::int AS n,
           (('x' || substr(md5('pay-method:' || right(o.order_number, 5)), 1, 7))::bit(28)::int) % 100 AS r_method,
           (('x' || substr(md5('pay-time:' || right(o.order_number, 5)), 1, 7))::bit(28)::int) % 10 AS r_time
    FROM sales.orders o
    WHERE o.order_number LIKE 'NXM-2026-%'
),
classified AS MATERIALIZED (
    SELECT op.*,
           CASE
               WHEN op.r_method < 55 THEN 'cod'
               WHEN op.r_method < 75 THEN 'bkash'
               WHEN op.r_method < 90 THEN 'card'
               ELSE 'nagad'
           END AS payment_method
    FROM order_payments op
),
resolved AS MATERIALIZED (
    SELECT c.*,
           CASE
               WHEN c.status = 'delivered' THEN 'completed'
               WHEN c.status = 'refunded' THEN 'refunded'
               WHEN c.status = 'cancelled' THEN
                   CASE WHEN c.payment_method = 'cod' THEN 'failed' ELSE 'refunded' END
               WHEN c.payment_method = 'cod' THEN 'pending'
               ELSE 'completed'
           END AS payment_status,
           c.created_at + make_interval(mins => 1 + c.r_time) AS paid_at
    FROM classified c
),
final AS (
    SELECT r.*,
           CASE r.payment_method
               WHEN 'cod' THEN NULL
               WHEN 'card' THEN 'stripe'
               ELSE 'sslcommerz'
           END AS gateway,
           CASE r.payment_method
               WHEN 'cod' THEN NULL
               WHEN 'card' THEN 'ch_' || substr(md5('pay-txn:' || r.n), 1, 20)
               ELSE 'SSL' || upper(substr(md5('pay-txn:' || r.n), 1, 16))
           END AS gateway_transaction_id,
           CASE r.payment_status
               WHEN 'pending' THEN r.paid_at
               WHEN 'completed' THEN
                   CASE WHEN r.payment_method = 'cod'
                        THEN r.paid_at + interval '3 days'
                        ELSE r.paid_at + interval '5 minutes' END
               WHEN 'failed' THEN r.paid_at + interval '1 day'
               WHEN 'refunded' THEN r.paid_at + interval '2 days'
           END AS payment_updated_at
    FROM resolved r
)
INSERT INTO payments (order_id, amount, payment_method, gateway, gateway_transaction_id, status, created_at, updated_at)
SELECT order_id, total_amount, payment_method, gateway, gateway_transaction_id, payment_status, paid_at, payment_updated_at
FROM final
ORDER BY n;
