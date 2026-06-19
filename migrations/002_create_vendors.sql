-- 002_create_vendors.sql
-- Vendor profiles — extends a user row with seller-specific data.

CREATE TABLE vendors (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    store_name          VARCHAR(150) NOT NULL,
    store_slug          VARCHAR(100) NOT NULL UNIQUE,
    store_description   TEXT,
    commission_rate     DECIMAL(5,2) NOT NULL DEFAULT 10.00,
    status              VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'suspended')),
    payout_method       VARCHAR(50),
    payout_details      JSONB,
    created_at          TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMP NOT NULL DEFAULT NOW(),
    deleted_at          TIMESTAMP NULL
);

-- Vendors browsing/admin queue will filter by status constantly
CREATE INDEX idx_vendors_status ON vendors(status) WHERE deleted_at IS NULL;

-- Storefront will look up vendors by slug on every store page visit
CREATE INDEX idx_vendors_slug ON vendors(store_slug) WHERE deleted_at IS NULL;

-- Reuse the same updated_at trigger function from migration 001
CREATE TRIGGER set_updated_at
BEFORE UPDATE ON vendors
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();