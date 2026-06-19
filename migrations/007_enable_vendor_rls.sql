-- 007_enable_vendor_rls.sql
-- Creates a least-privilege app role and enforces vendor data isolation via RLS

-- This role is what NestJS will actually connect as — never the superuser.
CREATE ROLE nexamart_app LOGIN PASSWORD 'nexamart_app_secret_change_in_production';

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO nexamart_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO nexamart_app;

-- Enable Row-Level Security on products
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- Policy: if app.current_vendor_id is set on the session, only show that vendor's rows.
-- If it's not set (e.g. an admin/buyer-facing query), all rows remain visible —
-- your app sets this variable only when a vendor-authenticated request comes in.
CREATE POLICY vendor_isolation_products ON products
    USING (
        current_setting('app.current_vendor_id', true) IS NULL
        OR vendor_id = current_setting('app.current_vendor_id', true)::uuid
    );