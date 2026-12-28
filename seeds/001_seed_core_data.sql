-- 001_seed_core_data.sql
-- Hand-written foundational data: categories, users, vendors

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ─────────────────────────────────────────────
-- CATEGORIES — a small realistic hierarchy
-- ─────────────────────────────────────────────
INSERT INTO categories (id, parent_id, name, slug, description) VALUES
    ('11111111-1111-1111-1111-111111111101', NULL, 'Electronics', 'electronics', 'Phones, laptops, gadgets'),
    ('11111111-1111-1111-1111-111111111102', NULL, 'Fashion', 'fashion', 'Clothing and accessories'),
    ('11111111-1111-1111-1111-111111111103', NULL, 'Home & Living', 'home-living', 'Furniture and home goods');

INSERT INTO categories (id, parent_id, name, slug, description) VALUES
    ('11111111-1111-1111-1111-111111111201', '11111111-1111-1111-1111-111111111101', 'Phones', 'phones', 'Smartphones and accessories'),
    ('11111111-1111-1111-1111-111111111202', '11111111-1111-1111-1111-111111111101', 'Laptops', 'laptops', 'Laptops and notebooks'),
    ('11111111-1111-1111-1111-111111111203', '11111111-1111-1111-1111-111111111102', 'Men''s Clothing', 'mens-clothing', 'Shirts, pants, jackets'),
    ('11111111-1111-1111-1111-111111111204', '11111111-1111-1111-1111-111111111102', 'Women''s Clothing', 'womens-clothing', 'Dresses, tops, accessories');

-- Leaf categories that give the seeded catalog product types beyond the
-- original four leaves. Existing IDs and slugs above are unchanged.
INSERT INTO categories (id, parent_id, name, slug, description) VALUES
    ('11111111-1111-1111-1111-111111111205', '11111111-1111-1111-1111-111111111101', 'Audio & Headphones', 'audio', 'Headphones, earbuds and speakers'),
    ('11111111-1111-1111-1111-111111111206', '11111111-1111-1111-1111-111111111101', 'Cameras', 'cameras', 'Instant, mirrorless and compact cameras'),
    ('11111111-1111-1111-1111-111111111207', '11111111-1111-1111-1111-111111111101', 'Gadgets & Accessories', 'gadgets', 'Smartwatches, power banks and desk gadgets'),
    ('11111111-1111-1111-1111-111111111208', '11111111-1111-1111-1111-111111111102', 'Footwear', 'footwear', 'Sneakers, boots, sandals and loafers'),
    ('11111111-1111-1111-1111-111111111209', '11111111-1111-1111-1111-111111111102', 'Accessories', 'accessories', 'Watches, bags, sunglasses and belts'),
    ('11111111-1111-1111-1111-111111111210', '11111111-1111-1111-1111-111111111103', 'Furniture', 'furniture', 'Seating, tables and storage'),
    ('11111111-1111-1111-1111-111111111211', '11111111-1111-1111-1111-111111111103', 'Kitchen & Dining', 'kitchen', 'Cookware, drinkware and tableware'),
    ('11111111-1111-1111-1111-111111111212', '11111111-1111-1111-1111-111111111103', 'Decor & Lighting', 'decor', 'Lamps, cushions, rugs and wall decor');


-- ─────────────────────────────────────────────
-- USERS — 1 admin, 6 vendors (5 approved sellers + 1 pending applicant), 10 buyers
-- All passwords are: Password123!
-- ─────────────────────────────────────────────
INSERT INTO users (id, email, password_hash, role, first_name, last_name, is_active, email_verified) VALUES
    ('22222222-2222-2222-2222-222222222001', 'admin@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'admin', 'Damian', 'Admin', TRUE, TRUE);

INSERT INTO users (id, email, password_hash, role, first_name, last_name, is_active, email_verified) VALUES
    ('22222222-2222-2222-2222-222222222101', 'vendor1@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Rahim', 'Khan', TRUE, TRUE),
    ('22222222-2222-2222-2222-222222222102', 'vendor2@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Karim', 'Ahmed', TRUE, TRUE),
    ('22222222-2222-2222-2222-222222222103', 'vendor3@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Fatima', 'Begum', TRUE, TRUE),
    ('22222222-2222-2222-2222-222222222104', 'vendor4@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Nasrin', 'Sultana', TRUE, TRUE),
    ('22222222-2222-2222-2222-222222222105', 'vendor5@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Imran', 'Hossain', TRUE, TRUE),
    ('22222222-2222-2222-2222-222222222106', 'vendor6@nexamart.com', crypt('Password123!', gen_salt('bf', 12)), 'vendor', 'Tanvir', 'Rahman', TRUE, TRUE);

INSERT INTO users (id, email, password_hash, role, first_name, last_name, is_active, email_verified)
SELECT
    ('33333333-3333-3333-3333-' || LPAD(n::text, 12, '0'))::uuid,
    'buyer' || n || '@nexamart.com',
    crypt('Password123!', gen_salt('bf', 12)),
    'buyer',
    'Buyer',
    'Number' || n,
    TRUE,
    TRUE
FROM generate_series(1, 10) AS n;


-- ─────────────────────────────────────────────
-- VENDORS — linked 1-to-1 with the 6 vendor users (last one pending approval)
-- ─────────────────────────────────────────────
INSERT INTO vendors (user_id, store_name, store_slug, store_description, commission_rate, status) VALUES
    ('22222222-2222-2222-2222-222222222101', 'Rahim Electronics', 'rahim-electronics', 'Best deals on phones and laptops', 10.00, 'approved'),
    ('22222222-2222-2222-2222-222222222102', 'Karim Fashion House', 'karim-fashion', 'Trendy menswear and accessories', 12.50, 'approved'),
    ('22222222-2222-2222-2222-222222222103', 'Fatima Boutique', 'fatima-boutique', 'Women''s fashion and accessories', 12.50, 'approved'),
    ('22222222-2222-2222-2222-222222222104', 'Nasrin Home Goods', 'nasrin-home-goods', 'Quality home and living essentials', 8.00, 'approved'),
    ('22222222-2222-2222-2222-222222222105', 'Imran Gadgets', 'imran-gadgets', 'Latest gadgets and accessories', 10.00, 'approved'),
    ('22222222-2222-2222-2222-222222222106', 'Tanvir Crafts', 'tanvir-crafts', 'Handmade crafts and artisan home decor', 10.00, 'pending');