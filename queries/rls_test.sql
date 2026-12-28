-- 011 RLS isolation checks. Runs in a rolled-back transaction as the
-- least-privilege `marketplace` role (used by AI/tools; same RLS as services).
-- Usage: psql -U postgres -d nexamart -v ON_ERROR_STOP=1 -f rls_test.sql
BEGIN;
SET LOCAL ROLE marketplace;

DO $test$
DECLARE
    buyer1 uuid := '33333333-3333-3333-3333-000000000001';
    buyer2 uuid := '33333333-3333-3333-3333-000000000002';
    buyer_order uuid;
    other_order uuid;
    other_buyer uuid;
    leaked bigint;
    owner_vendor uuid;
    peer_vendor uuid;
BEGIN
    -- Buyer context: only own orders/payments/account visible.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_vendor_id', '', true);
    PERFORM set_config('app.current_user_id', buyer1::text, true);

    SELECT id INTO buyer_order FROM sales.orders WHERE user_id = buyer1 ORDER BY created_at LIMIT 1;
    IF buyer_order IS NULL THEN
        RAISE EXCEPTION 'Seed is missing an order for buyer1';
    END IF;

    SELECT count(*) INTO leaked FROM sales.orders WHERE user_id <> buyer1;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer1 can see % foreign orders', leaked; END IF;

    SELECT count(*) INTO leaked FROM sales.payments p
      JOIN sales.orders o ON o.id = p.order_id WHERE o.user_id <> buyer1;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer1 can see % foreign payments', leaked; END IF;

    SELECT count(*) INTO leaked FROM identity.users WHERE role = 'buyer' AND id <> buyer1;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer1 can see % other buyers', leaked; END IF;

    -- Another buyer cannot read buyer1's order or sessions.
    PERFORM set_config('app.current_user_id', buyer2::text, true);
    SELECT count(*) INTO leaked FROM sales.orders WHERE id = buyer_order;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer2 can read buyer1 order'; END IF;
    SELECT count(*) INTO leaked FROM sales.payments WHERE order_id = buyer_order;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer2 can read buyer1 payments'; END IF;
    SELECT count(*) INTO leaked FROM identity.sessions WHERE user_id = buyer1;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Buyer2 can read buyer1 sessions'; END IF;

    -- Vendor isolation: only own items/orders/payouts.
    SELECT i.vendor_id INTO owner_vendor FROM sales.order_items i WHERE i.order_id = buyer_order LIMIT 1;
    SELECT id INTO peer_vendor FROM identity.vendors WHERE id <> owner_vendor ORDER BY id LIMIT 1;
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', owner_vendor::text, true);

    SELECT count(*) INTO leaked FROM sales.order_items WHERE vendor_id <> owner_vendor;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Vendor sees % foreign order items', leaked; END IF;

    SELECT count(*) INTO leaked FROM sales.orders o
      WHERE NOT EXISTS (SELECT 1 FROM sales.order_items i
                        WHERE i.order_id = o.id AND i.vendor_id = owner_vendor);
    IF leaked <> 0 THEN RAISE EXCEPTION 'Vendor sees % unrelated orders', leaked; END IF;

    SELECT count(*) INTO leaked FROM sales.payouts WHERE vendor_id <> owner_vendor;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Vendor sees % foreign payouts', leaked; END IF;

    PERFORM set_config('app.current_vendor_id', peer_vendor::text, true);
    SELECT count(*) INTO leaked FROM sales.order_items WHERE vendor_id = owner_vendor;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Peer vendor sees owner vendor order items'; END IF;

    -- Borrower cannot see secrets without any context.
    PERFORM set_config('app.current_vendor_id', '', true);
    SELECT count(*) INTO leaked FROM sales.orders;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Unscoped role sees orders'; END IF;
    SELECT count(*) INTO leaked FROM sales.payments;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Unscoped role sees payments'; END IF;
    SELECT count(*) INTO leaked FROM sales.outbox;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Unscoped role sees outbox'; END IF;
    SELECT count(*) INTO leaked FROM sales.payouts;
    IF leaked <> 0 THEN RAISE EXCEPTION 'Unscoped role sees payouts'; END IF;

    -- Admin context sees everything.
    PERFORM set_config('app.is_admin', 'yes', true);
    SELECT count(*) INTO leaked FROM sales.orders;
    IF leaked = 0 THEN RAISE EXCEPTION 'Admin cannot see orders'; END IF;
    SELECT count(*) INTO leaked FROM identity.users;
    IF leaked = 0 THEN RAISE EXCEPTION 'Admin cannot see users'; END IF;

    -- Buyer cancel/order updates remain possible only for their own order.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', buyer1::text, true);
    UPDATE sales.orders SET status = status WHERE id = buyer_order;
    IF NOT FOUND THEN RAISE EXCEPTION 'Buyer cannot touch own order'; END IF;
    UPDATE sales.orders SET status = status WHERE user_id <> buyer1;
    IF FOUND THEN RAISE EXCEPTION 'Buyer updated a foreign order'; END IF;
END
$test$;
ROLLBACK;
