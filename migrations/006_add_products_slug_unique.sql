-- 006_add_products_slug_unique.sql
-- Schema fix: slug must be unique — storefront routing and sitemap depend on it

ALTER TABLE products ADD CONSTRAINT products_slug_key UNIQUE (slug);