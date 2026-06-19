-- 003_create_categories_and_products.sql

-- ─────────────────────────────────────────────
-- CATEGORIES — self-referencing hierarchy
-- ─────────────────────────────────────────────
CREATE TABLE categories (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    parent_id   UUID REFERENCES categories(id) ON DELETE SET NULL,
    name        VARCHAR(100) NOT NULL,
    slug        VARCHAR(100) NOT NULL UNIQUE,
    description TEXT,
    created_at  TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMP NOT NULL DEFAULT NOW(),
    deleted_at  TIMESTAMP NULL
);

-- Storefront category pages will look up by slug constantly
CREATE INDEX idx_categories_slug ON categories(slug) WHERE deleted_at IS NULL;

-- Lets us quickly find all children of a given category
CREATE INDEX idx_categories_parent ON categories(parent_id) WHERE deleted_at IS NULL;

CREATE TRIGGER set_updated_at
BEFORE UPDATE ON categories
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();


-- ─────────────────────────────────────────────
-- PRODUCTS — owned by a vendor, belongs to a category
-- ─────────────────────────────────────────────
CREATE TABLE products (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vendor_id       UUID NOT NULL REFERENCES vendors(id) ON DELETE CASCADE,
    category_id     UUID REFERENCES categories(id) ON DELETE SET NULL,
    sku             VARCHAR(50) NOT NULL,
    name            VARCHAR(255) NOT NULL,
    slug            VARCHAR(255) NOT NULL,
    description     TEXT,
    price           DECIMAL(10,2) NOT NULL CHECK (price >= 0),
    stock_quantity  INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    status          VARCHAR(20) NOT NULL DEFAULT 'draft'
                        CHECK (status IN ('draft', 'active', 'inactive', 'out_of_stock')),
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMP NULL,

    -- SKU only needs to be unique within a single vendor's catalog
    UNIQUE(vendor_id, sku)
);

-- Storefront product pages look up by slug
CREATE INDEX idx_products_slug ON products(slug) WHERE deleted_at IS NULL;

-- Vendor dashboard "my products" queries filter by vendor_id constantly
CREATE INDEX idx_products_vendor ON products(vendor_id) WHERE deleted_at IS NULL;

-- Category browsing pages filter by category_id
CREATE INDEX idx_products_category ON products(category_id) WHERE deleted_at IS NULL;

-- Storefront only shows active products — this index speeds that filter up
CREATE INDEX idx_products_status ON products(status) WHERE deleted_at IS NULL;

CREATE TRIGGER set_updated_at
BEFORE UPDATE ON products
FOR EACH ROW
EXECUTE FUNCTION trigger_set_updated_at();


-- ─────────────────────────────────────────────
-- PRODUCT_IMAGES — one product can have many images
-- ─────────────────────────────────────────────
CREATE TABLE product_images (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    image_url   VARCHAR(500) NOT NULL,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at  TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_product_images_product ON product_images(product_id);