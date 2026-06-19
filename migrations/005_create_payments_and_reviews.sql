-- 005_create_payments_and_reviews.sql

-- ─────────────────────────────────────────────
-- PAYMENTS — one or more payment attempts per order
-- ─────────────────────────────────────────────
CREATE TABLE payments (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id                UUID NOT NULL REFERENCES orders(id),
    amount                  DECIMAL(10,2) NOT NULL CHECK (amount >= 0),
    payment_method          VARCHAR(50) NOT NULL,   -- e.g. 'card', 'bkash', 'cod'
    gateway                 VARCHAR(50),             -- e.g. 'stripe', 'sslcommerz'
    gateway_transaction_id  VARCHAR(255),
    status                  VARCHAR(20) NOT NULL DEFAULT 'pending'
                                CHECK (status IN ('pending', 'completed', 'failed', 'refunded')),
    created_at              TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Order detail page fetches all payment attempts for one order
CREATE INDEX idx_payments_order ON payments(order_id);

-- Admin/finance dashboards filter by status (e.g. "show all failed payments")
CREATE INDEX idx_payments_status ON payments(status);

CREATE TRIGGER set_updated_at
BEFORE UPDATE ON payments
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();


-- ─────────────────────────────────────────────
-- REVIEWS — one review per user per product
-- ─────────────────────────────────────────────
CREATE TABLE reviews (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id         UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    user_id            UUID NOT NULL REFERENCES users(id),
    rating             INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment            TEXT,
    verified_purchase  BOOLEAN NOT NULL DEFAULT FALSE,
    created_at         TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at         TIMESTAMP NOT NULL DEFAULT NOW(),
    deleted_at         TIMESTAMP NULL,

    -- A user can only review a given product once
    UNIQUE(product_id, user_id)
);

-- Product page fetches all reviews for that product
CREATE INDEX idx_reviews_product ON reviews(product_id) WHERE deleted_at IS NULL;

CREATE TRIGGER set_updated_at
BEFORE UPDATE ON reviews
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();