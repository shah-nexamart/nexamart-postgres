-- Give the first demo page representative listings while retaining 1,000 SKUs.
WITH featured(n, name, category, price, image, description) AS (
  VALUES
    (1, 'Studio wireless headphones', 'electronics', 89, '1505740420928-5e560c06d30e', 'Soft over-ear cushions and a lightweight headband for long listening sessions.'),
    (2, 'Everyday leather watch', 'fashion', 65, '1523275335684-37898b6baf30', 'A minimalist dial and a slim adjustable band designed for everyday wear.'),
    (3, 'Classic court sneakers', 'fashion', 74, '1542291026-7eec264c27ff', 'Lightweight trainers with a cushioned sole and a bright red finish.'),
    (4, 'Lounge chair', 'home-living', 165, '1567538096630-e0c55bd6374c', 'A compact upholstered seat for your favorite reading corner.'),
    (5, 'Instant camera', 'electronics', 119, '1526170375885-4d8ecf77b99f', 'Frame your favorite moments and print a keepsake on the spot.'),
    (6, 'Remote desk lamp', 'home-living', 42, '1507473885765-e6ed057f782c', 'Focused light and an adjustable neck for a desk or bedside table.'),
    (7, 'Day trip backpack', 'fashion', 58, '1553062407-98eeb64c6a62', 'A compact carryall with a spacious main pocket and padded shoulder straps.'),
    (8, 'Portable speaker', 'electronics', 69, '1608043152269-423dbba4e7e1', 'Room-filling sound in a portable wireless speaker.'),
    (9, 'Weekend sunglasses', 'fashion', 36, '1511499767150-a48a237f0083', 'A lightweight frame with tinted lenses and a soft case.'),
    (10, 'Everyday smartphone', 'phones', 349, '1511707171634-5f897ff02aa9', 'A bright touchscreen and a high-resolution camera for everyday use.'),
    (11, 'Work laptop', 'laptops', 759, '1496181133206-80ce9b88a853', 'A slim notebook with a full-size keyboard and a portable design.'),
    (12, 'Ceramic coffee mug', 'home-living', 18, '1514228742587-6b1558fcca3d', 'A simple glazed mug for your morning coffee or afternoon tea.')
), updated AS (
  UPDATE products p SET name=f.name, price=f.price, category_id=c.id,
    description=f.description, status='active', stock_quantity=25,
    created_at=now() - f.n * interval '1 minute',
    vendor_id=(SELECT id FROM vendors WHERE store_slug=CASE f.n%3
      WHEN 0 THEN 'imran-gadgets' WHEN 1 THEN 'rahim-electronics' ELSE 'karim-fashion' END)
  FROM featured f JOIN categories c ON c.slug=f.category
  WHERE p.sku='SKU-'||lpad(f.n::text,5,'0')
  RETURNING p.id,f.image
)
INSERT INTO product_images(product_id,image_url)
SELECT id, 'https://images.unsplash.com/photo-'||image||'?auto=format&fit=crop&w=800&q=80' FROM updated;
UPDATE products SET created_at = now() - interval '2 days'
WHERE sku LIKE 'SKU-%' AND substring(sku FROM 5)::int > 12;
