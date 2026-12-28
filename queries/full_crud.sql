-- full_crud.sql
-- End-to-end Create / Read / Update / Delete (or soft-delete) verification for
-- every marketplace entity: users, vendors, products + product_images, orders,
-- order_items, payments, reviews and vendor payouts.
--
-- Everything runs inside one transaction that is rolled back, as the
-- least-privilege `marketplace` login (inherits nexamart_app). Row-level
-- security is therefore enforced for real: each section switches the local GUCs
-- (app.current_user_id, app.current_vendor_id, app.is_admin, app.login) and
-- asserts both the allowed operations and the isolation failures. Any broken
-- policy or constraint raises an exception and, with ON_ERROR_STOP=1, fails
-- the script loudly.
--
-- Usage:
--   psql -U postgres -d nexamart -v ON_ERROR_STOP=1 -f full_crud.sql
--
-- Requires the demo seeds (001..008) because it builds on seeded buyers
-- (buyer1 / buyer2), approved vendors and an active product. Every run uses
-- fresh gen_random_uuid() markers, so the script is re-runnable and leaves no
-- rows behind (ROLLBACK at the end).

\echo '=== full_crud.sql: CRUD + RLS for users, vendors, catalog, orders, reviews, payouts ==='

BEGIN;
SET LOCAL ROLE marketplace;

DO $test$
DECLARE
    -- Fixed principals from seeds 001 / 001b.
    c_buyer1 constant uuid := '33333333-3333-3333-3333-000000000001';
    c_buyer2 constant uuid := '33333333-3333-3333-3333-000000000002';

    -- Unique run marker (used for e-mail, slugs, SKUs, order number, request_key).
    v_marker uuid := gen_random_uuid();
    v_short  text;

    -- Rows created by this script.
    v_user         uuid;
    v_vendor       uuid;
    v_peer_vendor  uuid;
    v_category     uuid;
    v_product      uuid;
    v_image        uuid;
    v_order        uuid;
    v_order_number text;
    v_item         uuid;
    v_payment      uuid;
    v_review       uuid;
    v_payout       uuid;

    -- Seeded rows looked up at runtime (never hard-code generated vendor/product ids).
    v_seed_product uuid;
    v_seed_vendor  uuid;
    v_seed_name    text;
    v_seed_price   numeric(10, 2);
    v_seed_item    uuid;
    v_other_vendor uuid;

    -- Scratch variables for assertions.
    v_rec    record;
    v_rows   integer;
    v_count  bigint;
    v_num    numeric(12, 2);
BEGIN
    v_short := substr(replace(v_marker::text, '-', ''), 1, 12);

    -- Clean baseline context: no identity, no admin, no bypass flags.
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', '', true);
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.login', '', true);
    PERFORM set_config('app.checkout', '', true);
    PERFORM set_config('app.outbox_worker', '', true);

    -- =====================================================================
    -- 1. USERS (identity.users)
    -- =====================================================================
    -- 1a. CREATE: registration happens before the actor is known, so no
    --     current_user_id is set yet. users_insert WITH CHECK (true) allows the
    --     write, and app.login = 'yes' lets RETURNING read the new row back
    --     (without it the SELECT policy hides the row and PostgreSQL reports a
    --     confusing RLS violation on RETURNING).
    PERFORM set_config('app.login', 'yes', true);
    INSERT INTO identity.users (email, password_hash, role, first_name, last_name)
    VALUES (
        'crud-' || v_marker::text || '@nexamart.test',
        crypt('CrudPass123!', gen_salt('bf', 4)),
        'vendor',
        'Crud',
        'Tester'
    )
    RETURNING id INTO v_user;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_user IS NULL THEN
        RAISE EXCEPTION 'USERS create failed';
    END IF;
    PERFORM set_config('app.login', '', true);

    -- 1b. READ own profile as the new user.
    PERFORM set_config('app.current_user_id', v_user::text, true);
    SELECT * INTO STRICT v_rec FROM identity.users WHERE id = v_user;
    IF v_rec.email <> 'crud-' || v_marker::text || '@nexamart.test'
       OR v_rec.role <> 'vendor' OR v_rec.first_name <> 'Crud'
       OR v_rec.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'USERS read own profile returned an unexpected row: %', v_rec;
    END IF;

    -- 1c. UPDATE own profile (the set_updated_at trigger refreshes updated_at).
    UPDATE identity.users
       SET first_name = 'Crudina', phone = '+8801700000001'
     WHERE id = v_user
    RETURNING * INTO STRICT v_rec;
    IF v_rec.first_name <> 'Crudina' OR v_rec.phone <> '+8801700000001' THEN
        RAISE EXCEPTION 'USERS update own profile failed';
    END IF;

    -- 1d. ISOLATION: buyer1 cannot read or update the new user's row.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    PERFORM set_config('app.current_vendor_id', '', true);
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.login', '', true);

    SELECT count(*) INTO v_count FROM identity.users WHERE id = v_user;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'USERS RLS leak: buyer1 can read the new user';
    END IF;

    UPDATE identity.users SET first_name = 'Hijacked' WHERE id = v_user;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'USERS RLS leak: buyer1 updated the new user';
    END IF;

    -- 1e. Login path: app.login = 'yes' is the short-lived flag used before the
    --     actor is known (email lookup). It exposes the row; clearing it hides
    --     the row again.
    PERFORM set_config('app.login', 'yes', true);
    SELECT count(*) INTO v_count FROM identity.users WHERE id = v_user;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'USERS login lookup failed: app.login=yes should expose the row';
    END IF;
    PERFORM set_config('app.login', '', true);
    SELECT count(*) INTO v_count FROM identity.users WHERE id = v_user;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'USERS login flag still exposes rows after reset';
    END IF;

    -- 1f. Soft delete + restore as self.
    PERFORM set_config('app.current_user_id', v_user::text, true);
    UPDATE identity.users SET deleted_at = NOW() WHERE id = v_user
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NULL THEN
        RAISE EXCEPTION 'USERS self soft-delete did not set deleted_at';
    END IF;
    SELECT count(*) INTO v_count FROM identity.users
     WHERE id = v_user AND deleted_at IS NULL;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'USERS soft-deleted account still matches active lookup';
    END IF;
    UPDATE identity.users SET deleted_at = NULL WHERE id = v_user
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'USERS restore (deleted_at = NULL) failed';
    END IF;

    -- 1g. Hard DELETE is admin-only: self-delete removes nothing.
    DELETE FROM identity.users WHERE id = v_user;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'USERS RLS failure: non-admin hard-deleted a user';
    END IF;

    -- =====================================================================
    -- 2. VENDORS (identity.vendors)
    -- =====================================================================
    -- 2a. CREATE: the new user applies for a store. vendors_insert requires
    --     user_id = current_user_id for non-admins; status starts as 'pending'.
    PERFORM set_config('app.current_user_id', v_user::text, true);
    PERFORM set_config('app.current_vendor_id', '', true);
    INSERT INTO identity.vendors
        (user_id, store_name, store_slug, store_description, commission_rate, status, payout_method, payout_details)
    VALUES (
        v_user,
        'CRUD Test Store ' || v_short,
        'crud-store-' || v_marker::text,
        'Temporary store created by full_crud.sql',
        10.00,
        'pending',
        'bank_transfer',
        jsonb_build_object('bank', 'CRUD Bank', 'account_last4', '0000')
    )
    RETURNING id INTO v_vendor;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_vendor IS NULL THEN
        RAISE EXCEPTION 'VENDORS create failed';
    END IF;

    -- READ own pending store.
    SELECT * INTO STRICT v_rec FROM identity.vendors WHERE id = v_vendor;
    IF v_rec.user_id <> v_user OR v_rec.status <> 'pending' OR v_rec.commission_rate <> 10.00 THEN
        RAISE EXCEPTION 'VENDORS read own store returned an unexpected row: %', v_rec;
    END IF;

    -- Public isolation: a pending store is invisible to buyers.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    SELECT count(*) INTO v_count FROM identity.vendors WHERE id = v_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'VENDORS RLS leak: buyer1 can see a pending store';
    END IF;

    -- Back to the applicant: UPDATE own store profile.
    PERFORM set_config('app.current_user_id', v_user::text, true);
    UPDATE identity.vendors
       SET store_description = 'Updated by applicant', payout_method = 'bkash'
     WHERE id = v_vendor
    RETURNING * INTO STRICT v_rec;
    IF v_rec.store_description <> 'Updated by applicant' OR v_rec.payout_method <> 'bkash' THEN
        RAISE EXCEPTION 'VENDORS update own store failed';
    END IF;

    -- ISOLATION: the applicant cannot update a seeded store, even an approved
    -- one that is publicly readable.
    SELECT id INTO STRICT v_other_vendor FROM identity.vendors
     WHERE store_slug = 'rahim-electronics';
    UPDATE identity.vendors SET store_name = 'Hijacked store' WHERE id = v_other_vendor;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'VENDORS RLS leak: applicant updated another store';
    END IF;

    -- ISOLATION: a user cannot create a store for someone else (WITH CHECK).
    BEGIN
        INSERT INTO identity.vendors (user_id, store_name, store_slug)
        VALUES (c_buyer1, 'Forged store', 'forged-store-' || v_marker::text);
        RAISE EXCEPTION 'VENDORS RLS failure: created a store for another user';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from vendors_insert WITH CHECK
    END;

    -- 2b. Admin approves the store.
    PERFORM set_config('app.is_admin', 'yes', true);
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', '', true);
    UPDATE identity.vendors
       SET status = 'approved',
           commission_rate = 12.50,
           payout_details = payout_details || '{"approved_by":"admin-crud"}'::jsonb
     WHERE id = v_vendor
    RETURNING * INTO STRICT v_rec;
    IF v_rec.status <> 'approved' OR v_rec.commission_rate <> 12.50
       OR v_rec.payout_details ->> 'approved_by' IS DISTINCT FROM 'admin-crud' THEN
        RAISE EXCEPTION 'VENDORS admin approval failed: %', v_rec;
    END IF;

    -- Once approved, the store is publicly readable; buyers still cannot edit it.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    SELECT count(*) INTO v_count FROM identity.vendors WHERE id = v_vendor;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'VENDORS approved store is not publicly readable';
    END IF;
    UPDATE identity.vendors SET store_name = 'Hijacked store' WHERE id = v_vendor;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'VENDORS RLS failure: buyer1 updated an approved store';
    END IF;

    -- 2c. Admin soft-delete hides the store from the public; restore brings it back.
    PERFORM set_config('app.is_admin', 'yes', true);
    PERFORM set_config('app.current_user_id', '', true);
    UPDATE identity.vendors SET deleted_at = NOW() WHERE id = v_vendor
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NULL THEN
        RAISE EXCEPTION 'VENDORS admin soft-delete did not set deleted_at';
    END IF;

    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    SELECT count(*) INTO v_count FROM identity.vendors WHERE id = v_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'VENDORS RLS leak: buyer1 sees a soft-deleted store';
    END IF;

    PERFORM set_config('app.is_admin', 'yes', true);
    PERFORM set_config('app.current_user_id', '', true);
    UPDATE identity.vendors SET deleted_at = NULL WHERE id = v_vendor
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'VENDORS admin restore failed';
    END IF;

    -- 2d. Hard DELETE is admin-only: the owner vendor cannot delete its own row.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', v_user::text, true);
    DELETE FROM identity.vendors WHERE id = v_vendor;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'VENDORS RLS failure: vendor hard-deleted its own store';
    END IF;

    -- =====================================================================
    -- 3. PRODUCTS + PRODUCT_IMAGES (catalog.products, catalog.product_images)
    -- =====================================================================
    -- Vendor-only context (no current_user_id), as used for catalog requests.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', v_vendor::text, true);

    -- Pick a leaf category (categories_select is public) and a peer store.
    SELECT id INTO STRICT v_category FROM catalog.categories
     WHERE deleted_at IS NULL AND parent_id IS NOT NULL
     ORDER BY slug LIMIT 1;
    SELECT id INTO STRICT v_peer_vendor FROM identity.vendors
     WHERE id <> v_vendor AND status = 'approved' AND deleted_at IS NULL
     ORDER BY store_slug LIMIT 1;

    -- 3a. CREATE draft product with typed attributes JSON.
    INSERT INTO catalog.products
        (vendor_id, category_id, sku, name, slug, description, price, stock_quantity, status, attributes)
    VALUES (
        v_vendor,
        v_category,
        'CRUD-' || upper(v_short),
        'CRUD Test Listing ' || v_short,
        'crud-product-' || v_marker::text,
        'Temporary listing created by full_crud.sql',
        42.50,
        10,
        'draft',
        '{"brand":"CrudWorks","color":"Teal","warranty_months":12}'::jsonb
    )
    RETURNING id INTO v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_product IS NULL THEN
        RAISE EXCEPTION 'PRODUCTS create failed';
    END IF;

    -- READ own draft.
    SELECT * INTO STRICT v_rec FROM catalog.products WHERE id = v_product;
    IF v_rec.vendor_id <> v_vendor OR v_rec.status <> 'draft' OR v_rec.price <> 42.50
       OR v_rec.stock_quantity <> 10 OR (v_rec.attributes ->> 'brand') <> 'CrudWorks'
       OR (v_rec.attributes ->> 'warranty_months') <> '12' THEN
        RAISE EXCEPTION 'PRODUCTS read own draft returned an unexpected row: %', v_rec;
    END IF;

    -- UPDATE price, stock and attributes JSON.
    UPDATE catalog.products
       SET price = 39.95,
           stock_quantity = 7,
           attributes = attributes || '{"color":"Navy","waterproof":true}'::jsonb
     WHERE id = v_product
    RETURNING * INTO STRICT v_rec;
    IF v_rec.price <> 39.95 OR v_rec.stock_quantity <> 7
       OR (v_rec.attributes ->> 'color') <> 'Navy'
       OR (v_rec.attributes ->> 'waterproof')::boolean IS NOT TRUE THEN
        RAISE EXCEPTION 'PRODUCTS update price/stock/attributes failed: %', v_rec;
    END IF;

    -- ISOLATION: a peer vendor cannot see or write the draft.
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: peer vendor can see a foreign draft';
    END IF;
    UPDATE catalog.products SET price = 1.00 WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: peer vendor updated a foreign draft';
    END IF;
    DELETE FROM catalog.products WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: peer vendor deleted a foreign draft';
    END IF;

    -- ISOLATION: a vendor cannot insert a product under another vendor's id.
    BEGIN
        INSERT INTO catalog.products (vendor_id, category_id, sku, name, slug, price)
        VALUES (v_vendor, v_category, 'CRUD-PEER-' || upper(v_short),
                'Forged listing ' || v_short, 'forged-product-' || v_marker::text, 5.00);
        RAISE EXCEPTION 'PRODUCTS RLS failure: vendor created a listing for another store';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from manage_products WITH CHECK
    END;

    -- Public check: a draft is hidden from buyers.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    PERFORM set_config('app.current_vendor_id', '', true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: buyer1 can see a draft listing';
    END IF;

    -- 3b. Owner publishes the listing (status = 'active'): now public.
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', v_vendor::text, true);
    UPDATE catalog.products SET status = 'active' WHERE id = v_product
    RETURNING * INTO STRICT v_rec;
    IF v_rec.status <> 'active' THEN
        RAISE EXCEPTION 'PRODUCTS publish (status = active) failed';
    END IF;

    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'PRODUCTS published listing is not publicly readable';
    END IF;

    -- Peer vendor: an active listing is visible (visible_products SELECT is
    -- public), but write policies do not cover it. UPDATE and DELETE use the
    -- manage_products/checkout_inventory policies as their USING filter, so they
    -- silently match zero rows and leave price untouched.
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product AND status = 'active';
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'PRODUCTS: peer vendor should see an active listing via visible_products';
    END IF;
    UPDATE catalog.products SET price = 1.00 WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS failure: peer vendor updated a foreign active listing';
    END IF;
    DELETE FROM catalog.products WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS failure: peer vendor deleted a foreign active listing';
    END IF;
    -- The price is still 39.95 once the owning vendor looks again (checked below).

    -- ISOLATION: a peer vendor cannot attach an image to the listing.
    BEGIN
        INSERT INTO catalog.product_images (product_id, image_url, display_order)
        VALUES (v_product, 'https://example.test/crud/forged.jpg', 0);
        RAISE EXCEPTION 'PRODUCT_IMAGES RLS failure: peer vendor added an image to a foreign listing';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from product_images_manage WITH CHECK
    END;

    -- 3c. CREATE + READ + UPDATE product_image as the owning vendor.
    PERFORM set_config('app.current_vendor_id', v_vendor::text, true);
    INSERT INTO catalog.product_images (product_id, image_url, display_order)
    VALUES (v_product, 'https://example.test/crud/' || v_short || '-1.jpg', 1)
    RETURNING id INTO v_image;

    SELECT * INTO STRICT v_rec FROM catalog.product_images WHERE id = v_image;
    IF v_rec.product_id <> v_product OR v_rec.display_order <> 1 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES create/read returned an unexpected row: %', v_rec;
    END IF;

    UPDATE catalog.product_images
       SET image_url = 'https://example.test/crud/' || v_short || '-main.jpg',
           display_order = 0
     WHERE id = v_image
    RETURNING * INTO STRICT v_rec;
    IF v_rec.image_url <> 'https://example.test/crud/' || v_short || '-main.jpg'
       OR v_rec.display_order <> 0 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES update failed: %', v_rec;
    END IF;

    -- Peer vendor can read images (product_images_select is public) but cannot
    -- update or delete them.
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);
    UPDATE catalog.product_images SET display_order = 9 WHERE id = v_image;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES RLS leak: peer vendor updated a foreign image';
    END IF;
    DELETE FROM catalog.product_images WHERE id = v_image;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES RLS leak: peer vendor deleted a foreign image';
    END IF;

    -- 3d. Owner soft-deletes the listing. The row stays for the review section
    --     and is hard-deleted in the cleanup section (manage_products covers
    --     DELETE for the owning vendor and admins).
    PERFORM set_config('app.current_vendor_id', v_vendor::text, true);
    UPDATE catalog.products
       SET deleted_at = NOW(), status = 'inactive'
     WHERE id = v_product
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NULL OR v_rec.status <> 'inactive' THEN
        RAISE EXCEPTION 'PRODUCTS soft-delete did not set deleted_at + status inactive';
    END IF;

    -- Owner still sees the row (manage_products has no deleted_at filter).
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'PRODUCTS owner should still see its soft-deleted listing';
    END IF;

    -- Public (buyer and anonymous) can no longer see it.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    PERFORM set_config('app.current_vendor_id', '', true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: buyer1 sees a soft-deleted listing';
    END IF;
    PERFORM set_config('app.current_user_id', '', true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: anonymous scope sees a soft-deleted listing';
    END IF;

    -- Peer vendor loses even read access, and still cannot delete.
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: peer vendor sees a soft-deleted listing';
    END IF;
    DELETE FROM catalog.products WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS RLS leak: peer vendor deleted a soft-deleted foreign listing';
    END IF;

    -- =====================================================================
    -- 4. ORDERS + ORDER_ITEMS + PAYMENTS (sales schema)
    -- =====================================================================
    -- Buyer1 context.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_vendor_id', '', true);
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);

    -- Pick a seeded, publicly orderable product (active listing of an approved store).
    SELECT p.id, p.vendor_id, p.name, p.price
      INTO STRICT v_seed_product, v_seed_vendor, v_seed_name, v_seed_price
      FROM catalog.products p
      JOIN identity.vendors v
        ON v.id = p.vendor_id AND v.status = 'approved' AND v.deleted_at IS NULL
     WHERE p.status = 'active' AND p.deleted_at IS NULL AND p.stock_quantity >= 5
     ORDER BY p.sku
     LIMIT 1;

    -- 4a. CREATE order as buyer1 (orders_insert requires user_id = current_user_id).
    v_order_number := 'CRUD-' || upper(substr(v_short, 1, 12));
    INSERT INTO sales.orders
        (order_number, user_id, status, subtotal, shipping_cost, total_amount, shipping_address, request_key)
    VALUES (
        v_order_number,
        c_buyer1,
        'pending',
        v_seed_price * 2,
        5.00,
        v_seed_price * 2 + 5.00,
        jsonb_build_object(
            'street', 'House 1, CRUD Road',
            'city', 'Dhaka',
            'country', 'Bangladesh',
            'postal_code', '1207',
            'phone', '+8801700000002'
        ),
        v_marker
    )
    RETURNING id INTO v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_order IS NULL THEN
        RAISE EXCEPTION 'ORDERS create failed';
    END IF;

    -- CREATE order_item (price/name snapshot, shipped_at NULL).
    INSERT INTO sales.order_items
        (order_id, product_id, vendor_id, product_name, unit_price, quantity, line_total)
    VALUES (v_order, v_seed_product, v_seed_vendor, v_seed_name, v_seed_price, 2, v_seed_price * 2)
    RETURNING id INTO v_item;

    -- CREATE payment attempt (COD starts as pending).
    INSERT INTO sales.payments (order_id, amount, payment_method, status)
    VALUES (v_order, v_seed_price * 2 + 5.00, 'cod', 'pending')
    RETURNING id INTO v_payment;

    -- 4b. READ own order, item and payment as buyer1.
    SELECT * INTO STRICT v_rec FROM sales.orders WHERE id = v_order;
    IF v_rec.order_number <> v_order_number OR v_rec.user_id <> c_buyer1
       OR v_rec.status <> 'pending' OR v_rec.subtotal <> v_seed_price * 2
       OR v_rec.total_amount <> v_seed_price * 2 + 5.00
       OR (v_rec.shipping_address ->> 'city') <> 'Dhaka' THEN
        RAISE EXCEPTION 'ORDERS read own order returned an unexpected row: %', v_rec;
    END IF;

    SELECT * INTO STRICT v_rec FROM sales.order_items WHERE id = v_item;
    IF v_rec.order_id <> v_order OR v_rec.product_id <> v_seed_product
       OR v_rec.vendor_id <> v_seed_vendor OR v_rec.quantity <> 2
       OR v_rec.unit_price <> v_seed_price OR v_rec.line_total <> v_seed_price * 2
       OR v_rec.shipped_at IS NOT NULL THEN
        RAISE EXCEPTION 'ORDER_ITEMS read own item returned an unexpected row: %', v_rec;
    END IF;

    SELECT * INTO STRICT v_rec FROM sales.payments WHERE id = v_payment;
    IF v_rec.order_id <> v_order OR v_rec.amount <> v_seed_price * 2 + 5.00
       OR v_rec.payment_method <> 'cod' OR v_rec.status <> 'pending' THEN
        RAISE EXCEPTION 'PAYMENTS read own payment returned an unexpected row: %', v_rec;
    END IF;

    -- Relationship helpers used by the order service agree with buyer1.
    IF NOT sales.user_owns_order(v_order) THEN
        RAISE EXCEPTION 'ORDERS helper user_owns_order() returned false for the buyer';
    END IF;
    IF sales.unshipped_items_count(v_order) <> 1 THEN
        RAISE EXCEPTION 'ORDER_ITEMS helper unshipped_items_count() expected 1, got %',
            sales.unshipped_items_count(v_order);
    END IF;

    -- 4c. UPDATE: buyer1 confirms the order and edits the shipping address.
    UPDATE sales.orders
       SET status = 'confirmed',
           shipping_address = shipping_address || '{"city":"Chattogram","postal_code":"4000","note":"Leave at reception"}'::jsonb
     WHERE id = v_order
    RETURNING * INTO STRICT v_rec;
    IF v_rec.status <> 'confirmed'
       OR (v_rec.shipping_address ->> 'city') <> 'Chattogram'
       OR (v_rec.shipping_address ->> 'postal_code') <> '4000'
       OR (v_rec.shipping_address ->> 'note') <> 'Leave at reception' THEN
        RAISE EXCEPTION 'ORDERS buyer update failed: %', v_rec;
    END IF;

    -- Buyer1 switches the payment attempt to bKash (still pending).
    UPDATE sales.payments
       SET payment_method = 'bkash',
           gateway = 'sslcommerz',
           gateway_transaction_id = 'CRUD-' || upper(v_short)
     WHERE id = v_payment
    RETURNING * INTO STRICT v_rec;
    IF v_rec.payment_method <> 'bkash' OR v_rec.gateway <> 'sslcommerz'
       OR v_rec.gateway_transaction_id <> 'CRUD-' || upper(v_short)
       OR v_rec.status <> 'pending' THEN
        RAISE EXCEPTION 'PAYMENTS buyer update failed: %', v_rec;
    END IF;

    -- 4d. ISOLATION: buyer2 can neither read nor touch buyer1's order rows.
    PERFORM set_config('app.current_user_id', c_buyer2::text, true);

    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: buyer2 can read buyer1''s order';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE order_id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: buyer2 can read buyer1''s items';
    END IF;
    SELECT count(*) INTO v_count FROM sales.payments WHERE order_id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYMENTS RLS leak: buyer2 can read buyer1''s payments';
    END IF;

    UPDATE sales.orders SET status = 'cancelled' WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: buyer2 updated buyer1''s order';
    END IF;
    UPDATE sales.order_items SET quantity = 99 WHERE id = v_item;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: buyer2 updated buyer1''s item';
    END IF;
    UPDATE sales.payments SET status = 'completed' WHERE id = v_payment;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PAYMENTS RLS leak: buyer2 updated buyer1''s payment';
    END IF;

    DELETE FROM sales.orders WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS failure: buyer2 deleted buyer1''s order';
    END IF;
    DELETE FROM sales.order_items WHERE id = v_item;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS failure: buyer2 deleted buyer1''s item';
    END IF;
    DELETE FROM sales.payments WHERE id = v_payment;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PAYMENTS RLS failure: buyer2 deleted buyer1''s payment';
    END IF;

    -- Forged INSERTs by buyer2 violate the WITH CHECK clauses (42501).
    BEGIN
        INSERT INTO sales.orders (order_number, user_id, subtotal, shipping_cost, total_amount, shipping_address)
        VALUES ('CRUD-FORGED-' || upper(substr(v_short, 1, 6)), c_buyer1, 10.00, 0, 10.00, '{}'::jsonb);
        RAISE EXCEPTION 'ORDERS RLS failure: buyer2 placed an order for buyer1';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from orders_insert WITH CHECK
    END;

    BEGIN
        INSERT INTO sales.order_items
            (order_id, product_id, vendor_id, product_name, unit_price, quantity, line_total)
        VALUES (v_order, v_seed_product, v_seed_vendor, v_seed_name, v_seed_price, 1, v_seed_price);
        RAISE EXCEPTION 'ORDER_ITEMS RLS failure: buyer2 added an item to buyer1''s order';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from order_items_insert WITH CHECK
    END;

    BEGIN
        INSERT INTO sales.payments (order_id, amount, payment_method, status)
        VALUES (v_order, 1.00, 'cod', 'pending');
        RAISE EXCEPTION 'PAYMENTS RLS failure: buyer2 added a payment to buyer1''s order';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from payments_insert WITH CHECK
    END;

    -- 4e. Buyer1 cancels the order (mirrors the service: pending payments are
    --     marked failed), then soft-deletes the order.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);

    UPDATE sales.orders SET status = 'cancelled' WHERE id = v_order
    RETURNING * INTO STRICT v_rec;
    IF v_rec.status <> 'cancelled' THEN
        RAISE EXCEPTION 'ORDERS buyer cancel failed';
    END IF;

    UPDATE sales.payments SET status = 'failed'
     WHERE order_id = v_order AND status = 'pending';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'PAYMENTS cancel cleanup expected 1 pending payment, updated %', v_rows;
    END IF;
    SELECT * INTO STRICT v_rec FROM sales.payments WHERE id = v_payment;
    IF v_rec.status <> 'failed' THEN
        RAISE EXCEPTION 'PAYMENTS cancel cleanup left status = %', v_rec.status;
    END IF;

    UPDATE sales.orders SET deleted_at = NOW() WHERE id = v_order
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NULL THEN
        RAISE EXCEPTION 'ORDERS soft-delete did not set deleted_at';
    END IF;

    -- SELECT policies have no deleted_at filter: the buyer still sees the
    -- soft-deleted order and its children, while the app-level active filter
    -- (deleted_at IS NULL) hides it.
    SELECT * INTO STRICT v_rec FROM sales.orders WHERE id = v_order;
    IF v_rec.deleted_at IS NULL OR v_rec.status <> 'cancelled' THEN
        RAISE EXCEPTION 'ORDERS buyer should still see its own soft-deleted order: %', v_rec;
    END IF;
    SELECT count(*) INTO v_count FROM sales.orders
     WHERE id = v_order AND deleted_at IS NULL;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS soft-deleted order still matches the active (deleted_at IS NULL) filter';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE order_id = v_order;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'ORDER_ITEMS buyer should still see the soft-deleted order''s items';
    END IF;
    SELECT count(*) INTO v_count FROM sales.payments WHERE id = v_payment;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'PAYMENTS buyer should still see the soft-deleted order''s payment';
    END IF;

    -- Buyer2 and an anonymous scope still see nothing.
    PERFORM set_config('app.current_user_id', c_buyer2::text, true);
    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: buyer2 sees buyer1''s soft-deleted order';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE order_id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: buyer2 sees items of a soft-deleted order';
    END IF;
    SELECT count(*) INTO v_count FROM sales.payments WHERE order_id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYMENTS RLS leak: buyer2 sees payments of a soft-deleted order';
    END IF;

    PERFORM set_config('app.current_user_id', '', true);
    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: anonymous scope sees a soft-deleted order';
    END IF;

    -- Hard DELETE stays admin-only: buyer1 cannot delete its own order.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    DELETE FROM sales.orders WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS failure: buyer deleted its own order';
    END IF;

    -- =====================================================================
    -- 5. REVIEWS (catalog.reviews)
    -- =====================================================================
    -- Buyer1 reviews the (now soft-deleted) listing created in section 3.
    -- Reviews RLS checks authorship only, so this works regardless of listing
    -- visibility, and the row is not referenced by FK from anything we delete.
    INSERT INTO catalog.reviews (product_id, user_id, rating, comment, verified_purchase)
    VALUES (
        v_product,
        c_buyer1,
        5,
        'CRUD review ' || v_short || ': solid build and quick delivery.',
        TRUE
    )
    RETURNING id INTO v_review;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_review IS NULL THEN
        RAISE EXCEPTION 'REVIEWS create failed';
    END IF;

    -- READ own review.
    SELECT * INTO STRICT v_rec FROM catalog.reviews WHERE id = v_review;
    IF v_rec.product_id <> v_product OR v_rec.user_id <> c_buyer1 OR v_rec.rating <> 5
       OR v_rec.comment <> 'CRUD review ' || v_short || ': solid build and quick delivery.' THEN
        RAISE EXCEPTION 'REVIEWS read own review returned an unexpected row: %', v_rec;
    END IF;

    -- A live review is public: buyer2 and an anonymous scope can read it.
    PERFORM set_config('app.current_user_id', c_buyer2::text, true);
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'REVIEWS: buyer2 should see a live review';
    END IF;
    PERFORM set_config('app.current_user_id', '', true);
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'REVIEWS: anonymous scope should see a live review';
    END IF;

    -- UPDATE own review.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    UPDATE catalog.reviews
       SET rating = 4,
           comment = 'Updated CRUD review ' || v_short || ': good value overall.'
     WHERE id = v_review
    RETURNING * INTO STRICT v_rec;
    IF v_rec.rating <> 4
       OR v_rec.comment <> 'Updated CRUD review ' || v_short || ': good value overall.' THEN
        RAISE EXCEPTION 'REVIEWS update own review failed: %', v_rec;
    END IF;

    -- ISOLATION: buyer2 cannot update, delete or forge a review as buyer1.
    PERFORM set_config('app.current_user_id', c_buyer2::text, true);
    UPDATE catalog.reviews SET rating = 1 WHERE id = v_review;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'REVIEWS RLS leak: buyer2 updated buyer1''s review';
    END IF;
    DELETE FROM catalog.reviews WHERE id = v_review;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'REVIEWS RLS failure: buyer2 deleted buyer1''s review';
    END IF;
    BEGIN
        INSERT INTO catalog.reviews (product_id, user_id, rating, comment)
        VALUES (v_product, c_buyer1, 1, 'Forged review by buyer2');
        RAISE EXCEPTION 'REVIEWS RLS failure: buyer2 inserted a review attributed to buyer1';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from reviews_insert WITH CHECK
    END;

    -- Soft delete by the author. Only the author (and admins) still see it;
    -- the public and other buyers no longer do.
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    UPDATE catalog.reviews SET deleted_at = NOW() WHERE id = v_review
    RETURNING * INTO STRICT v_rec;
    IF v_rec.deleted_at IS NULL THEN
        RAISE EXCEPTION 'REVIEWS soft-delete did not set deleted_at';
    END IF;

    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'REVIEWS author should still see its own soft-deleted review';
    END IF;
    PERFORM set_config('app.current_user_id', c_buyer2::text, true);
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'REVIEWS RLS leak: buyer2 sees a soft-deleted review';
    END IF;
    PERFORM set_config('app.current_user_id', '', true);
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'REVIEWS RLS leak: anonymous scope sees a soft-deleted review';
    END IF;

    -- =====================================================================
    -- 6. VENDOR OPERATIONS (seeded approved vendor owning the CRUD order item)
    -- =====================================================================
    -- Vendor-only context, exactly as scope() sets it for the seller center.
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', v_seed_vendor::text, true);
    PERFORM set_config('app.login', '', true);

    -- Pick a different approved store to test peer isolation.
    SELECT id INTO STRICT v_peer_vendor FROM identity.vendors
     WHERE id <> v_seed_vendor AND status = 'approved' AND deleted_at IS NULL
     ORDER BY store_slug LIMIT 1;

    -- 6a. READ own order items, and only own.
    SELECT count(*) INTO v_count FROM sales.order_items WHERE vendor_id = v_seed_vendor;
    IF v_count = 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS vendor cannot see its own items';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE vendor_id <> v_seed_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: vendor sees foreign items';
    END IF;

    -- The owning vendor still sees the buyer''s soft-deleted CRUD order (and
    -- its item) through vendor_has_order(); the buyer''s contact is exposed to
    -- order participants through identity.user_contact_for_order().
    SELECT * INTO STRICT v_rec FROM sales.orders WHERE id = v_order;
    IF v_rec.status <> 'cancelled' OR v_rec.deleted_at IS NULL THEN
        RAISE EXCEPTION 'ORDERS owning vendor read unexpected CRUD order: %', v_rec;
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE order_id = v_order;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'ORDER_ITEMS owning vendor should see the CRUD order item';
    END IF;
    IF NOT sales.vendor_has_order(v_order) THEN
        RAISE EXCEPTION 'ORDERS helper vendor_has_order() returned false for the owning vendor';
    END IF;
    IF sales.unshipped_items_count(v_order) <> 1 THEN
        RAISE EXCEPTION 'ORDER_ITEMS helper unshipped_items_count() expected 1 for the vendor, got %',
            sales.unshipped_items_count(v_order);
    END IF;
    SELECT count(*) INTO v_count FROM identity.user_contact_for_order(v_order);
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'ORDERS helper user_contact_for_order() should expose buyer1''s contact to the vendor';
    END IF;

    -- A seeded unshipped item of this vendor in a pending/confirmed order, used
    -- to exercise the vendor shipping update.
    SELECT oi.id INTO v_seed_item
      FROM sales.order_items oi
      JOIN sales.orders o ON o.id = oi.order_id
     WHERE oi.vendor_id = v_seed_vendor
       AND oi.shipped_at IS NULL
       AND o.status IN ('pending', 'confirmed')
       AND o.deleted_at IS NULL
     ORDER BY oi.created_at DESC
     LIMIT 1;
    IF v_seed_item IS NULL THEN
        RAISE EXCEPTION 'Seed has no unshipped pending/confirmed item for the chosen vendor';
    END IF;

    -- 6b. ISOLATION: a peer vendor sees none of it and cannot update anything.
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);

    SELECT count(*) INTO v_count FROM sales.order_items WHERE id = v_seed_item;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: peer vendor reads a foreign item';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE vendor_id = v_seed_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: peer vendor reads foreign items in bulk';
    END IF;
    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: peer vendor sees an order it is not part of';
    END IF;
    SELECT count(*) INTO v_count FROM identity.user_contact_for_order(v_order);
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS helper user_contact_for_order() leaked buyer contact to a peer vendor';
    END IF;

    UPDATE sales.order_items SET shipped_at = NOW() WHERE id = v_seed_item;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS RLS leak: peer vendor shipped a foreign item';
    END IF;
    UPDATE sales.orders SET status = 'delivered' WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS leak: peer vendor updated an unrelated order';
    END IF;

    -- 6c. Owning vendor marks its line as shipped (order_items_update).
    PERFORM set_config('app.current_vendor_id', v_seed_vendor::text, true);
    UPDATE sales.order_items SET shipped_at = NOW() WHERE id = v_seed_item
    RETURNING * INTO STRICT v_rec;
    IF v_rec.shipped_at IS NULL OR v_rec.vendor_id <> v_seed_vendor THEN
        RAISE EXCEPTION 'ORDER_ITEMS vendor shipping update failed: %', v_rec;
    END IF;

    -- 6d. Vendor requests a payout for its own store (payouts_insert WITH CHECK).
    INSERT INTO sales.payouts (vendor_id, amount)
    VALUES (v_seed_vendor, 125.50)
    RETURNING id INTO v_payout;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 OR v_payout IS NULL THEN
        RAISE EXCEPTION 'PAYOUTS vendor request failed';
    END IF;

    SELECT * INTO STRICT v_rec FROM sales.payouts WHERE id = v_payout;
    IF v_rec.vendor_id <> v_seed_vendor OR v_rec.amount <> 125.50
       OR v_rec.status <> 'pending' THEN
        RAISE EXCEPTION 'PAYOUTS read own payout returned an unexpected row: %', v_rec;
    END IF;

    -- A vendor cannot approve its own payout: payouts_update USING is admin-only,
    -- so the UPDATE silently matches zero rows.
    UPDATE sales.payouts SET status = 'approved' WHERE id = v_payout;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS RLS failure: vendor approved its own payout';
    END IF;

    -- 6e. Peer vendor cannot read, update, delete or forge payouts.
    PERFORM set_config('app.current_vendor_id', v_peer_vendor::text, true);
    SELECT count(*) INTO v_count FROM sales.payouts WHERE id = v_payout;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS RLS leak: peer vendor reads a foreign payout';
    END IF;
    SELECT count(*) INTO v_count FROM sales.payouts WHERE vendor_id = v_seed_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS RLS leak: peer vendor reads foreign payouts in bulk';
    END IF;
    UPDATE sales.payouts SET status = 'rejected' WHERE id = v_payout;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS RLS failure: peer vendor updated a foreign payout';
    END IF;
    DELETE FROM sales.payouts WHERE id = v_payout;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS RLS failure: peer vendor deleted a foreign payout';
    END IF;

    BEGIN
        INSERT INTO sales.payouts (vendor_id, amount) VALUES (v_seed_vendor, 999.00);
        RAISE EXCEPTION 'PAYOUTS RLS failure: peer vendor requested a payout for another store';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL; -- expected: 42501 from payouts_insert WITH CHECK
    END;

    -- 6f. A vendor cannot delete an order (orders_delete is admin-only).
    PERFORM set_config('app.current_vendor_id', v_seed_vendor::text, true);
    DELETE FROM sales.orders WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
        RAISE EXCEPTION 'ORDERS RLS failure: vendor deleted an order';
    END IF;

    -- =====================================================================
    -- 7. ADMIN OPERATIONS (app.is_admin = 'yes', identity cleared)
    -- =====================================================================
    PERFORM set_config('app.is_admin', 'yes', true);
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', '', true);
    PERFORM set_config('app.login', '', true);

    -- READ everything: all tables are visible to the admin, including the
    -- soft-deleted rows created above.
    SELECT count(*) INTO v_count FROM identity.users;
    IF v_count < 18 THEN RAISE EXCEPTION 'ADMIN cannot read all users (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM identity.vendors;
    IF v_count < 7 THEN RAISE EXCEPTION 'ADMIN cannot read all vendors (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM catalog.products;
    IF v_count < 1001 THEN RAISE EXCEPTION 'ADMIN cannot read all products (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM catalog.product_images;
    IF v_count < 1 THEN RAISE EXCEPTION 'ADMIN cannot read product images'; END IF;
    SELECT count(*) INTO v_count FROM catalog.reviews;
    IF v_count < 1 THEN RAISE EXCEPTION 'ADMIN cannot read reviews'; END IF;
    SELECT count(*) INTO v_count FROM sales.orders;
    IF v_count < 501 THEN RAISE EXCEPTION 'ADMIN cannot read all orders (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM sales.order_items;
    IF v_count < 942 THEN RAISE EXCEPTION 'ADMIN cannot read all order items (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM sales.payments;
    IF v_count < 501 THEN RAISE EXCEPTION 'ADMIN cannot read all payments (% rows)', v_count; END IF;
    SELECT count(*) INTO v_count FROM sales.payouts;
    IF v_count < 1 THEN RAISE EXCEPTION 'ADMIN cannot read payouts'; END IF;

    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 1 THEN RAISE EXCEPTION 'ADMIN cannot see the soft-deleted CRUD order'; END IF;
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 1 THEN RAISE EXCEPTION 'ADMIN cannot see the soft-deleted CRUD review'; END IF;
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 1 THEN RAISE EXCEPTION 'ADMIN cannot see the soft-deleted CRUD product'; END IF;
    SELECT count(*) INTO v_count FROM identity.user_contact_for_order(v_order);
    IF v_count <> 1 THEN RAISE EXCEPTION 'ADMIN helper user_contact_for_order() returned no row'; END IF;

    -- Admin approves the vendor payout.
    UPDATE sales.payouts SET status = 'approved' WHERE id = v_payout
    RETURNING * INTO STRICT v_rec;
    IF v_rec.status <> 'approved' THEN
        RAISE EXCEPTION 'PAYOUTS admin approval failed: %', v_rec;
    END IF;

    -- =====================================================================
    -- 8. CLEANUP: hard DELETE through the delete policies (all rolled back)
    -- =====================================================================
    -- 8a. Review: the author deletes its own soft-deleted review (reviews_delete).
    PERFORM set_config('app.is_admin', 'no', true);
    PERFORM set_config('app.current_user_id', c_buyer1::text, true);
    PERFORM set_config('app.current_vendor_id', '', true);
    DELETE FROM catalog.reviews WHERE id = v_review;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'REVIEWS author hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    SELECT count(*) INTO v_count FROM catalog.reviews WHERE id = v_review;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'REVIEWS row still readable after delete';
    END IF;

    -- 8b. Product: the owning vendor deletes its own soft-deleted listing
    --     (manage_products also covers DELETE). product_images cascade.
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', v_vendor::text, true);
    SELECT count(*) INTO v_count FROM catalog.product_images WHERE product_id = v_product;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES expected 1 image before cleanup, found %', v_count;
    END IF;
    DELETE FROM catalog.products WHERE id = v_product;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'PRODUCTS owner hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    SELECT count(*) INTO v_count FROM catalog.products WHERE id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCTS row still readable after delete';
    END IF;
    SELECT count(*) INTO v_count FROM catalog.product_images WHERE product_id = v_product;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PRODUCT_IMAGES were not cascade-deleted with the product';
    END IF;
    IF catalog.manages_product(v_product) THEN
        RAISE EXCEPTION 'PRODUCTS helper manages_product() should be false after delete';
    END IF;

    -- 8c. Order + payment: admin deletes the payment first (no cascade from
    --     orders to payments), then the order (order_items cascade).
    PERFORM set_config('app.is_admin', 'yes', true);
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_vendor_id', '', true);

    DELETE FROM sales.payments WHERE id = v_payment;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'PAYMENTS admin hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    DELETE FROM sales.orders WHERE id = v_order;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'ORDERS admin hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    SELECT count(*) INTO v_count FROM sales.orders WHERE id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDERS row still readable after admin delete';
    END IF;
    SELECT count(*) INTO v_count FROM sales.order_items WHERE order_id = v_order;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'ORDER_ITEMS were not cascade-deleted with the order';
    END IF;
    SELECT count(*) INTO v_count FROM sales.payments WHERE id = v_payment;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYMENTS row still readable after admin delete';
    END IF;

    -- 8d. Payout: admin deletes the approved payout.
    DELETE FROM sales.payouts WHERE id = v_payout;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'PAYOUTS admin hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    SELECT count(*) INTO v_count FROM sales.payouts WHERE id = v_payout;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'PAYOUTS row still readable after admin delete';
    END IF;

    -- 8e. Vendor + user: admin deletes the test store and its account.
    DELETE FROM identity.vendors WHERE id = v_vendor;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'VENDORS admin hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    DELETE FROM identity.users WHERE id = v_user;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
        RAISE EXCEPTION 'USERS admin hard-delete expected 1 row, deleted %', v_rows;
    END IF;
    SELECT count(*) INTO v_count FROM identity.vendors WHERE id = v_vendor;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'VENDORS row still readable after admin delete';
    END IF;
    SELECT count(*) INTO v_count FROM identity.users WHERE id = v_user;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'USERS row still readable after admin delete';
    END IF;

    RAISE NOTICE 'full_crud.sql: all CRUD and RLS assertions passed (marker %)', v_marker;
END
$test$;

ROLLBACK;
