-- The service sets the vendor identity inside its transaction. A pooled connection
-- may keep an empty setting after COMMIT, which must never grant extra access.
ALTER ROLE nexamart_app NOLOGIN PASSWORD NULL;
DROP POLICY vendor_isolation_products ON products;
CREATE POLICY visible_products ON products FOR SELECT USING (
  status = 'active' AND deleted_at IS NULL
);
CREATE POLICY manage_products ON products USING (
  current_setting('app.is_admin', true) = 'yes'
  OR vendor_id = NULLIF(current_setting('app.current_vendor_id', true), '')::uuid
);
CREATE POLICY checkout_inventory ON products FOR UPDATE USING (
  current_setting('app.checkout', true) = 'yes'
);
ALTER TABLE orders ADD COLUMN request_key uuid;
CREATE UNIQUE INDEX one_checkout ON orders(user_id, request_key);
ALTER TABLE order_items ADD COLUMN shipped_at timestamptz;
ALTER TABLE products ADD COLUMN attributes jsonb NOT NULL DEFAULT '{}';
ALTER TABLE vendors ADD CONSTRAINT valid_commission CHECK (commission_rate BETWEEN 0 AND 100);

CREATE TABLE sessions (
  token_hash text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL
);
CREATE INDEX sessions_owner ON sessions(user_id);
CREATE TABLE payouts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  vendor_id uuid NOT NULL REFERENCES vendors(id),
  amount numeric(12,2) NOT NULL CHECK (amount > 0),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX payout_vendor ON payouts(vendor_id,status);
CREATE TABLE settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  shipping numeric(10,2) NOT NULL DEFAULT 5 CHECK (shipping >= 0)
);
INSERT INTO settings DEFAULT VALUES;
CREATE TABLE outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz
);
CREATE INDEX queued_events ON outbox(created_at) WHERE sent_at IS NULL;
GRANT SELECT,INSERT,UPDATE,DELETE ON sessions,payouts,settings,outbox TO nexamart_app;

-- Services keep separate namespaces and a shared transactional catalog for checkout.
CREATE SCHEMA identity;
CREATE SCHEMA catalog;
CREATE SCHEMA sales;
GRANT USAGE ON SCHEMA identity,catalog,sales TO nexamart_app;
CREATE VIEW identity.accounts WITH (security_invoker=true) AS SELECT * FROM users;
CREATE VIEW catalog.listings WITH (security_invoker=true) AS SELECT * FROM products;
CREATE VIEW sales.purchases WITH (security_invoker=true) AS SELECT * FROM orders;
GRANT SELECT ON identity.accounts,catalog.listings,sales.purchases TO nexamart_app;
