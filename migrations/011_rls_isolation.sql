-- 011_rls_isolation.sql
-- Extends row-level security from catalog.products to identity, catalog and
-- sales tables. The application connects as `nexamart_app` (via `marketplace`)
-- and sets local GUCs inside each transaction through scope() / dedicated
-- guards. SECURITY DEFINER helpers keep cross-table policy checks acyclic.

GRANT USAGE ON SCHEMA identity, catalog, sales TO nexamart_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA identity, catalog, sales TO nexamart_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA identity, catalog, sales TO nexamart_app;

-- ---- GUC helpers ----------------------------------------------------------

CREATE OR REPLACE FUNCTION sales.current_user_uuid() RETURNS uuid
LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('app.current_user_id', true), '')::uuid
$$;

CREATE OR REPLACE FUNCTION sales.current_vendor_uuid() RETURNS uuid
LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('app.current_vendor_id', true), '')::uuid
$$;

CREATE OR REPLACE FUNCTION sales.is_admin() RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT current_setting('app.is_admin', true) = 'yes'
$$;

-- ---- Acyclic relationship helpers (owner bypasses RLS) --------------------

CREATE OR REPLACE FUNCTION sales.vendor_has_order(p_order uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = sales, pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM sales.order_items i
    WHERE i.order_id = p_order
      AND i.vendor_id = sales.current_vendor_uuid()
  )
$$;

CREATE OR REPLACE FUNCTION sales.user_owns_order(p_order uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = sales, pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM sales.orders o
    WHERE o.id = p_order
      AND o.user_id = sales.current_user_uuid()
  )
$$;

CREATE OR REPLACE FUNCTION sales.unshipped_items_count(p_order uuid) RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = sales, pg_catalog AS $$
  SELECT CASE
    WHEN sales.is_admin()
      OR sales.user_owns_order(p_order)
      OR sales.vendor_has_order(p_order)
    THEN (SELECT count(*) FROM sales.order_items i
          WHERE i.order_id = p_order AND i.shipped_at IS NULL)
    ELSE NULL
  END
$$;

CREATE OR REPLACE FUNCTION catalog.manages_product(p_product uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = catalog, pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM catalog.products p
    WHERE p.id = p_product
      AND p.deleted_at IS NULL
      AND (p.vendor_id = NULLIF(current_setting('app.current_vendor_id', true), '')::uuid)
  )
$$;

CREATE OR REPLACE FUNCTION identity.is_public_vendor_user(p_user uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = identity, pg_catalog AS $$
  SELECT EXISTS (
    SELECT 1 FROM identity.vendors v
    WHERE v.user_id = p_user
      AND v.status = 'approved'
      AND v.deleted_at IS NULL
  )
$$;

-- Allows an order participant (buyer, owning vendor, admin) to read the
-- counterparty contact details without exposing the whole users table.
CREATE OR REPLACE FUNCTION identity.user_contact_for_order(p_order uuid)
RETURNS TABLE(email text, phone text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = identity, sales, pg_catalog AS $$
  SELECT u.email::text, u.phone::text
  FROM sales.orders o
  JOIN identity.users u ON u.id = o.user_id
  WHERE o.id = p_order
    AND (
      sales.is_admin()
      OR o.user_id = sales.current_user_uuid()
      OR EXISTS (
        SELECT 1 FROM sales.order_items i
        WHERE i.order_id = o.id
          AND i.vendor_id = sales.current_vendor_uuid()
      )
    )
$$;

-- ---- identity.users -------------------------------------------------------

ALTER TABLE identity.users ENABLE ROW LEVEL SECURITY;

CREATE POLICY users_select ON identity.users FOR SELECT USING (
  sales.is_admin()
  OR id = sales.current_user_uuid()
  OR current_setting('app.login', true) = 'yes'
  OR identity.is_public_vendor_user(id)
);
CREATE POLICY users_insert ON identity.users FOR INSERT WITH CHECK (true);
CREATE POLICY users_update ON identity.users FOR UPDATE USING (
  sales.is_admin()
  OR id = sales.current_user_uuid()
  OR current_setting('app.login', true) = 'yes'
) WITH CHECK (
  sales.is_admin()
  OR id = sales.current_user_uuid()
  OR current_setting('app.login', true) = 'yes'
);
CREATE POLICY users_delete ON identity.users FOR DELETE USING (sales.is_admin());

-- ---- identity.vendors -----------------------------------------------------

ALTER TABLE identity.vendors ENABLE ROW LEVEL SECURITY;

CREATE POLICY vendors_select ON identity.vendors FOR SELECT USING (
  sales.is_admin()
  OR user_id = sales.current_user_uuid()
  OR (status = 'approved' AND deleted_at IS NULL)
);
CREATE POLICY vendors_insert ON identity.vendors FOR INSERT WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY vendors_update ON identity.vendors FOR UPDATE USING (
  sales.is_admin() OR user_id = sales.current_user_uuid()
) WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY vendors_delete ON identity.vendors FOR DELETE USING (sales.is_admin());

-- ---- identity.sessions ----------------------------------------------------

ALTER TABLE identity.sessions ENABLE ROW LEVEL SECURITY;

CREATE POLICY sessions_scope ON identity.sessions FOR ALL USING (
  sales.is_admin() OR user_id = sales.current_user_uuid()
) WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);

-- ---- identity.settings ----------------------------------------------------

ALTER TABLE identity.settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY settings_select ON identity.settings FOR SELECT USING (true);
CREATE POLICY settings_admin ON identity.settings FOR ALL USING (
  sales.is_admin()
) WITH CHECK (sales.is_admin());

-- ---- catalog.categories ---------------------------------------------------

ALTER TABLE catalog.categories ENABLE ROW LEVEL SECURITY;

CREATE POLICY categories_select ON catalog.categories FOR SELECT USING (true);
CREATE POLICY categories_admin ON catalog.categories FOR ALL USING (
  sales.is_admin()
) WITH CHECK (sales.is_admin());
-- Sellers only need to lock a category row (SELECT ... FOR SHARE) while
-- attaching a product so a concurrent archive cannot race the insert.
CREATE POLICY categories_lock ON catalog.categories FOR UPDATE USING (true) WITH CHECK (
  sales.is_admin()
);

-- ---- catalog.product_images -----------------------------------------------

ALTER TABLE catalog.product_images ENABLE ROW LEVEL SECURITY;

CREATE POLICY product_images_select ON catalog.product_images FOR SELECT USING (true);
CREATE POLICY product_images_manage ON catalog.product_images FOR ALL USING (
  sales.is_admin() OR catalog.manages_product(product_id)
) WITH CHECK (
  sales.is_admin() OR catalog.manages_product(product_id)
);

-- ---- catalog.reviews ------------------------------------------------------

ALTER TABLE catalog.reviews ENABLE ROW LEVEL SECURITY;

CREATE POLICY reviews_select ON catalog.reviews FOR SELECT USING (
  deleted_at IS NULL OR sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY reviews_insert ON catalog.reviews FOR INSERT WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY reviews_update ON catalog.reviews FOR UPDATE USING (
  sales.is_admin() OR user_id = sales.current_user_uuid()
) WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY reviews_delete ON catalog.reviews FOR DELETE USING (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);

-- ---- sales.orders ---------------------------------------------------------

ALTER TABLE sales.orders ENABLE ROW LEVEL SECURITY;

CREATE POLICY orders_select ON sales.orders FOR SELECT USING (
  sales.is_admin()
  OR user_id = sales.current_user_uuid()
  OR sales.vendor_has_order(id)
);
CREATE POLICY orders_insert ON sales.orders FOR INSERT WITH CHECK (
  sales.is_admin() OR user_id = sales.current_user_uuid()
);
CREATE POLICY orders_update ON sales.orders FOR UPDATE USING (
  sales.is_admin()
  OR user_id = sales.current_user_uuid()
  OR sales.vendor_has_order(id)
) WITH CHECK (
  sales.is_admin()
  OR user_id = sales.current_user_uuid()
  OR sales.vendor_has_order(id)
);
CREATE POLICY orders_delete ON sales.orders FOR DELETE USING (sales.is_admin());

-- ---- sales.order_items ----------------------------------------------------

ALTER TABLE sales.order_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY order_items_select ON sales.order_items FOR SELECT USING (
  sales.is_admin()
  OR sales.user_owns_order(order_id)
  OR vendor_id = sales.current_vendor_uuid()
);
CREATE POLICY order_items_insert ON sales.order_items FOR INSERT WITH CHECK (
  sales.is_admin() OR sales.user_owns_order(order_id)
);
CREATE POLICY order_items_update ON sales.order_items FOR UPDATE USING (
  sales.is_admin()
  OR sales.user_owns_order(order_id)
  OR vendor_id = sales.current_vendor_uuid()
) WITH CHECK (
  sales.is_admin()
  OR sales.user_owns_order(order_id)
  OR vendor_id = sales.current_vendor_uuid()
);
CREATE POLICY order_items_delete ON sales.order_items FOR DELETE USING (sales.is_admin());

-- ---- sales.payments -------------------------------------------------------

ALTER TABLE sales.payments ENABLE ROW LEVEL SECURITY;

CREATE POLICY payments_select ON sales.payments FOR SELECT USING (
  sales.is_admin() OR sales.user_owns_order(order_id)
);
CREATE POLICY payments_insert ON sales.payments FOR INSERT WITH CHECK (
  sales.is_admin() OR sales.user_owns_order(order_id)
);
CREATE POLICY payments_update ON sales.payments FOR UPDATE USING (
  sales.is_admin() OR sales.user_owns_order(order_id)
) WITH CHECK (
  sales.is_admin() OR sales.user_owns_order(order_id)
);
CREATE POLICY payments_delete ON sales.payments FOR DELETE USING (sales.is_admin());

-- ---- sales.payouts --------------------------------------------------------

ALTER TABLE sales.payouts ENABLE ROW LEVEL SECURITY;

CREATE POLICY payouts_select ON sales.payouts FOR SELECT USING (
  sales.is_admin() OR vendor_id = sales.current_vendor_uuid()
);
CREATE POLICY payouts_insert ON sales.payouts FOR INSERT WITH CHECK (
  sales.is_admin() OR vendor_id = sales.current_vendor_uuid()
);
CREATE POLICY payouts_update ON sales.payouts FOR UPDATE USING (
  sales.is_admin()
) WITH CHECK (sales.is_admin());
CREATE POLICY payouts_delete ON sales.payouts FOR DELETE USING (sales.is_admin());

-- ---- sales.outbox ---------------------------------------------------------

ALTER TABLE sales.outbox ENABLE ROW LEVEL SECURITY;

CREATE POLICY outbox_insert ON sales.outbox FOR INSERT WITH CHECK (true);
CREATE POLICY outbox_select ON sales.outbox FOR SELECT USING (
  sales.is_admin() OR current_setting('app.outbox_worker', true) = 'yes'
);
CREATE POLICY outbox_update ON sales.outbox FOR UPDATE USING (
  sales.is_admin() OR current_setting('app.outbox_worker', true) = 'yes'
) WITH CHECK (
  sales.is_admin() OR current_setting('app.outbox_worker', true) = 'yes'
);
CREATE POLICY outbox_delete ON sales.outbox FOR DELETE USING (sales.is_admin());
