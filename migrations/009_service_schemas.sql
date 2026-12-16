-- Move the existing tables in place. Security-invoker views keep the original
-- names available to SQL reports, legacy callers and the development seeds.
DROP VIEW identity.accounts, catalog.listings, sales.purchases;
DROP POLICY checkout_inventory ON products;
CREATE POLICY checkout_inventory ON products FOR ALL USING (
  current_setting('app.checkout',true) = 'yes'
);
ALTER TABLE public.users SET SCHEMA identity;
CREATE VIEW public.users WITH (security_invoker=true) AS SELECT * FROM identity.users;
ALTER TABLE public.vendors SET SCHEMA identity;
CREATE VIEW public.vendors WITH (security_invoker=true) AS SELECT * FROM identity.vendors;
ALTER TABLE public.sessions SET SCHEMA identity;
CREATE VIEW public.sessions WITH (security_invoker=true) AS SELECT * FROM identity.sessions;
ALTER TABLE public.settings SET SCHEMA identity;
CREATE VIEW public.settings WITH (security_invoker=true) AS SELECT * FROM identity.settings;
ALTER TABLE public.products SET SCHEMA catalog;
CREATE VIEW public.products WITH (security_invoker=true) AS SELECT * FROM catalog.products;
ALTER TABLE public.categories SET SCHEMA catalog;
CREATE VIEW public.categories WITH (security_invoker=true) AS SELECT * FROM catalog.categories;
ALTER TABLE public.product_images SET SCHEMA catalog;
CREATE VIEW public.product_images WITH (security_invoker=true) AS SELECT * FROM catalog.product_images;
ALTER TABLE public.reviews SET SCHEMA catalog;
CREATE VIEW public.reviews WITH (security_invoker=true) AS SELECT * FROM catalog.reviews;
ALTER TABLE public.orders SET SCHEMA sales;
CREATE VIEW public.orders WITH (security_invoker=true) AS SELECT * FROM sales.orders;
ALTER TABLE public.order_items SET SCHEMA sales;
CREATE VIEW public.order_items WITH (security_invoker=true) AS SELECT * FROM sales.order_items;
ALTER TABLE public.payments SET SCHEMA sales;
CREATE VIEW public.payments WITH (security_invoker=true) AS SELECT * FROM sales.payments;
ALTER TABLE public.payouts SET SCHEMA sales;
CREATE VIEW public.payouts WITH (security_invoker=true) AS SELECT * FROM sales.payouts;
ALTER TABLE public.outbox SET SCHEMA sales;
CREATE VIEW public.outbox WITH (security_invoker=true) AS SELECT * FROM sales.outbox;
GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA public TO nexamart_app;
