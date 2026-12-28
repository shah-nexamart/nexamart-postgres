-- Give the first demo page representative listings while retaining 1,000 SKUs.
-- Names, prices, descriptions, photographs and creation order stay the same as
-- the original demo fixtures. Vendors and leaf categories now match each item,
-- and attributes describe the product type for downstream search/specs use.
WITH featured(n, name, category, price, image, description, vendor, attributes) AS (
  VALUES
    (1, 'Studio wireless headphones', 'audio', 89, '1505740420928-5e560c06d30e', 'Soft over-ear cushions and a lightweight headband for long listening sessions.', 'rahim-electronics',
     '{"brand":"Auralis","model":"Studio Wireless","type":"over-ear headphones","connectivity":"Bluetooth 5.3","battery_hours":36,"noise_cancelling":true,"color":"Midnight Black","weight_g":245}'::jsonb),
    (2, 'Everyday leather watch', 'accessories', 65, '1523275335684-37898b6baf30', 'A minimalist dial and a slim adjustable band designed for everyday wear.', 'karim-fashion',
     '{"brand":"Brampton","model":"Everyday 38","type":"watch","color":"Tan Brown","material":"Leather","strap_material":"Full-grain leather","case_material":"Stainless steel","case_diameter_mm":38,"water_resistance_m":50,"movement":"Japanese quartz"}'::jsonb),
    (3, 'Classic court sneakers', 'footwear', 74, '1542291026-7eec264c27ff', 'Lightweight trainers with a cushioned sole and a bright red finish.', 'karim-fashion',
     '{"brand":"Cedar & Co","type":"sneakers","color":"Vintage Red","material":"Leather","size":"42","closure":"Lace-up","sole_material":"Rubber"}'::jsonb),
    (4, 'Lounge chair', 'furniture', 165, '1567538096630-e0c55bd6374c', 'A compact upholstered seat for your favorite reading corner.', 'nasrin-home-goods',
     '{"brand":"Hearthwood","type":"lounge chair","color":"Oatmeal","material":"Boucle fabric","frame_material":"Oak","dimensions":"74 x 78 x 82 cm","weight_kg":12.5,"assembly_required":false}'::jsonb),
    (5, 'Instant camera', 'cameras', 119, '1526170375885-4d8ecf77b99f', 'Frame your favorite moments and print a keepsake on the spot.', 'imran-gadgets',
     '{"brand":"Snapwell","model":"Snap One","type":"instant camera","color":"Mint","megapixels":4.5,"zoom":"Fixed 60mm","connectivity":"Bluetooth","film_format":"Mini instant film"}'::jsonb),
    (6, 'Remote desk lamp', 'decor', 42, '1507473885765-e6ed057f782c', 'Focused light and an adjustable neck for a desk or bedside table.', 'nasrin-home-goods',
     '{"brand":"Lumen Studio","type":"desk lamp","color":"Matte Black","material":"Aluminium","dimensions":"16 x 16 x 42 cm","power_source":"USB-C","wattage_w":8,"dimmable":true}'::jsonb),
    (7, 'Day trip backpack', 'accessories', 58, '1553062407-98eeb64c6a62', 'A compact carryall with a spacious main pocket and padded shoulder straps.', 'karim-fashion',
     '{"brand":"Trailmark","type":"backpack","color":"Charcoal","material":"Recycled nylon","capacity_litres":18,"dimensions":"45 x 28 x 14 cm","weight_kg":0.7}'::jsonb),
    (8, 'Portable speaker', 'audio', 69, '1608043152269-423dbba4e7e1', 'Room-filling sound in a portable wireless speaker.', 'rahim-electronics',
     '{"brand":"Auralis","model":"Go Mini","type":"portable speaker","color":"Ocean Blue","connectivity":"Bluetooth 5.2","battery_hours":14,"water_resistance":"IPX5","weight_g":480}'::jsonb),
    (9, 'Weekend sunglasses', 'accessories', 36, '1511499767150-a48a237f0083', 'A lightweight frame with tinted lenses and a soft case.', 'fatima-boutique',
     '{"brand":"Solace","type":"sunglasses","color":"Tortoise","frame_material":"Acetate","lens_color":"Green","uv_protection":"UV400"}'::jsonb),
    (10, 'Everyday smartphone', 'phones', 349, '1511707171634-5f897ff02aa9', 'A bright touchscreen and a high-resolution camera for everyday use.', 'rahim-electronics',
     '{"brand":"Nexa","model":"Nova 5","storage_gb":128,"ram_gb":8,"battery_mah":5000,"color":"Graphite","screen_inches":6.5,"network":"5G","main_camera_mp":50}'::jsonb),
    (11, 'Work laptop', 'laptops', 759, '1496181133206-80ce9b88a853', 'A slim notebook with a full-size keyboard and a portable design.', 'rahim-electronics',
     '{"brand":"Nexa","model":"Book Pro 14","cpu":"Intel Core i5-1335U","ram_gb":16,"storage_gb":512,"screen_inches":14.0,"color":"Silver","os":"Windows 11 Home","weight_kg":1.35}'::jsonb),
    (12, 'Ceramic coffee mug', 'kitchen', 18, '1514228742587-6b1558fcca3d', 'A simple glazed mug for your morning coffee or afternoon tea.', 'nasrin-home-goods',
     '{"brand":"Kiln & Clay","type":"coffee mug","material":"Stoneware","color":"Speckled Cream","capacity_ml":350,"dimensions":"9 x 9 x 10 cm","dishwasher_safe":true,"microwave_safe":true}'::jsonb)
), updated AS (
  UPDATE products p SET name=f.name, price=f.price, category_id=c.id,
    description=f.description, status='active', stock_quantity=25,
    attributes=f.attributes,
    created_at=now() - f.n * interval '1 minute',
    vendor_id=(SELECT id FROM vendors WHERE store_slug=f.vendor)
  FROM featured f JOIN categories c ON c.slug=f.category
  WHERE p.sku='SKU-'||lpad(f.n::text,5,'0')
  RETURNING p.id,f.image
)
INSERT INTO product_images(product_id,image_url)
SELECT id, 'https://images.unsplash.com/photo-'||image||'?auto=format&fit=crop&w=800&q=80' FROM updated;
UPDATE products SET created_at = now() - interval '2 days'
WHERE sku LIKE 'SKU-%' AND substring(sku FROM 5)::int > 12;
