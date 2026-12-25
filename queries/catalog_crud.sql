-- Seeded test DB only. Exercise ordinary writes under the application role.
-- The transaction leaves both the demo catalog and the role unchanged.
BEGIN;
SET LOCAL ROLE marketplace;
DO $test$
DECLARE
    owner_id uuid;
    peer_id uuid;
    listing_id uuid;
    marker text := gen_random_uuid()::text;
    stock int;
BEGIN
    SELECT id INTO STRICT owner_id FROM identity.vendors ORDER BY id LIMIT 1;
    SELECT id INTO STRICT peer_id FROM identity.vendors WHERE id <> owner_id ORDER BY id LIMIT 1;
    PERFORM set_config('app.current_vendor_id',owner_id::text,true);
    INSERT INTO catalog.products(vendor_id, sku, slug, name, price, stock_quantity, attributes)
    VALUES (owner_id, marker, marker, 'Local draft', 24.95, 3, '{"material":"cotton"}')
    RETURNING id INTO listing_id;
    SELECT stock_quantity INTO STRICT stock FROM catalog.products WHERE id=listing_id;
    IF stock <> 3 THEN RAISE EXCEPTION 'Incorrect initial stock'; END IF;
    UPDATE catalog.products SET stock_quantity = stock_quantity-1
    WHERE id=listing_id AND stock_quantity>0 RETURNING stock_quantity INTO STRICT stock;
    IF stock <> 2 THEN RAISE EXCEPTION 'Incorrect remaining stock'; END IF;

    PERFORM set_config('app.current_vendor_id',peer_id::text,true);
    IF EXISTS(SELECT FROM catalog.products WHERE id=listing_id) THEN
        RAISE EXCEPTION 'Draft visible to another seller';
    END IF;
    UPDATE catalog.products SET stock_quantity = 4 WHERE id=listing_id;
    IF FOUND THEN RAISE EXCEPTION 'Draft writable by another seller'; END IF;

    PERFORM set_config('app.current_vendor_id',owner_id::text,true);
    UPDATE catalog.products SET deleted_at = NOW() WHERE id=listing_id;
    IF EXISTS(SELECT FROM catalog.products WHERE id=listing_id AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Soft deletion failed';
    END IF;
    DELETE FROM catalog.products WHERE id=listing_id AND deleted_at IS NOT NULL;
    IF NOT FOUND THEN RAISE EXCEPTION 'Draft cleanup failed'; END IF;
END
$test$;
ROLLBACK;
