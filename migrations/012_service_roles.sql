-- 012_service_roles.sql
-- Per-service database roles. Each NestJS app connects as its own login role
-- (created by init.sh, inheriting the matching *_app group) and only receives
-- privileges on the schema it owns plus the minimum cross-schema reads/writes
-- its workflows need. RLS still applies to all of these roles.

CREATE ROLE nexamart_users_app NOLOGIN;
CREATE ROLE nexamart_products_app NOLOGIN;
CREATE ROLE nexamart_orders_app NOLOGIN;

GRANT USAGE ON SCHEMA identity, catalog, sales
  TO nexamart_users_app, nexamart_products_app, nexamart_orders_app;

-- user-service: identity tables, vendor payouts, outbox welcome events.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  identity.users, identity.vendors, identity.sessions, identity.settings
  TO nexamart_users_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON sales.payouts TO nexamart_users_app;
GRANT SELECT ON sales.orders, sales.order_items TO nexamart_users_app;
GRANT INSERT ON sales.outbox TO nexamart_users_app;
GRANT SELECT, UPDATE ON public.vendors, public.users TO nexamart_users_app;
GRANT SELECT ON public.orders, public.order_items, public.payouts TO nexamart_users_app;

-- product-service: catalog tables, read-only identity/sales context for joins.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  catalog.categories, catalog.products, catalog.product_images, catalog.reviews
  TO nexamart_products_app;
GRANT SELECT ON identity.users, identity.vendors TO nexamart_products_app;
GRANT SELECT ON sales.orders, sales.order_items TO nexamart_products_app;

-- order-service: sales tables, stock adjustments on catalog.products.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  sales.orders, sales.order_items, sales.payments, sales.outbox
  TO nexamart_orders_app;
GRANT SELECT, UPDATE ON catalog.products TO nexamart_orders_app;
GRANT SELECT ON identity.users, identity.vendors, identity.settings TO nexamart_orders_app;
-- Checkout locks the buyer row with SELECT ... FOR UPDATE; row-level security
-- still limits visibility and updates to the acting buyer's own account.
GRANT UPDATE (id) ON identity.users TO nexamart_orders_app;
-- Raw SQL in the order service reads legacy public views (security_invoker).
GRANT SELECT, UPDATE ON public.orders, public.users, public.outbox TO nexamart_orders_app;
GRANT SELECT ON public.order_items TO nexamart_orders_app;
