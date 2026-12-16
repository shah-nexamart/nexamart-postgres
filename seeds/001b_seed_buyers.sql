-- 001b_seed_buyers.sql
-- Fix: buyers need a UUID block that can never collide with vendor/admin IDs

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
FROM generate_series(1, 10) AS n
ON CONFLICT (email) DO NOTHING;
