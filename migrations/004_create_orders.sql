-- 004_create_orders.sql

-- ─────────────────────────────────────────────
-- ORDERS — one checkout, placed by one buyer
-- ─────────────────────────────────────────────
CREATE TABLE orders (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_number    VARCHAR(20) NOT NULL UNIQUE,
    user_id         UUID NOT NULL REFERENCES users(id),
    status          VARCHAR(20) NOT NULL DEFAULT 'pending'
                        CHECK (status IN ('pending', 'confirmed', 'shipped', 'delivered', 'cancelled', 'refunded')),
    subtotal        DECIMAL(10,2) NOT NULL CHECK (subtotal >= 0),
    shipping_cost   DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (shipping_cost >= 0),
    total_amount    DECIMAL(10,2) NOT NULL CHECK (total_amount >= 0),
    shipping_address JSONB NOT NULL,
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMP NULL
);

-- Buyer's "my orders" page filters by user_id constantly
CREATE INDEX idx_orders_user ON orders(user_id) WHERE deleted_at IS NULL;

-- Admin dashboard filters/sorts by status and date range
CREATE INDEX idx_orders_status ON orders(status) WHERE deleted_at IS NULL;
CREATE INDEX idx_orders_created ON orders(created_at) WHERE deleted_at IS NULL;

CREATE TRIGGER set_updated_at
BEFORE UPDATE ON orders
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();


-- ─────────────────────────────────────────────
-- ORDER_ITEMS — line items within an order, price snapshot
-- ─────────────────────────────────────────────
CREATE TABLE order_items (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id      UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id    UUID NOT NULL REFERENCES products(id),
    vendor_id     UUID NOT NULL REFERENCES vendors(id),
    product_name  VARCHAR(255) NOT NULL,    -- snapshot: name at time of order
    unit_price    DECIMAL(10,2) NOT NULL CHECK (unit_price >= 0),  -- snapshot: price at time of order
    quantity      INTEGER NOT NULL CHECK (quantity > 0),
    line_total    DECIMAL(10,2) NOT NULL CHECK (line_total >= 0),
    created_at    TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Order detail page fetches all items for one order
CREATE INDEX idx_order_items_order ON order_items(order_id);

-- Vendor revenue queries group by vendor_id — this index makes that fast
CREATE INDEX idx_order_items_vendor ON order_items(vendor_id);