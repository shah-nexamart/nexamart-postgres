-- 002_seed_products.sql
-- Generates 1,000 realistic products across the 5 vendors and 12 leaf categories.
-- Every vendor only sells categories that fit its store, attributes are
-- product-type specific (phones, laptops, clothing, home goods, ...), and all
-- pseudo-random choices come from deterministic md5() hashes so reruns match.
--
-- SKU / slug numbering stays SKU-00001..01000 and product-1..product-1000.
-- Seed 006 later replaces the first 12 rows with the curated demo listings.

CREATE TEMP TABLE seed_product_slots (
    n_start       integer NOT NULL,
    n_end         integer NOT NULL,
    category_slug text NOT NULL,
    vendor_slug   text NOT NULL
);

INSERT INTO seed_product_slots (n_start, n_end, category_slug, vendor_slug) VALUES
    -- First 12 slots match the featured listings overwritten by 006.
    (1, 1, 'audio', 'rahim-electronics'),
    (2, 2, 'accessories', 'karim-fashion'),
    (3, 3, 'footwear', 'karim-fashion'),
    (4, 4, 'furniture', 'nasrin-home-goods'),
    (5, 5, 'cameras', 'imran-gadgets'),
    (6, 6, 'decor', 'nasrin-home-goods'),
    (7, 7, 'accessories', 'karim-fashion'),
    (8, 8, 'audio', 'rahim-electronics'),
    (9, 9, 'accessories', 'fatima-boutique'),
    (10, 10, 'phones', 'rahim-electronics'),
    (11, 11, 'laptops', 'rahim-electronics'),
    (12, 12, 'kitchen', 'nasrin-home-goods'),
    -- Remaining 988 products. Totals per vendor:
    --   rahim-electronics 240 (phones 90, laptops 90, audio 60)
    --   imran-gadgets     140 (cameras 60, gadgets 80)
    --   karim-fashion     230 (mens-clothing 150, footwear 40, accessories 40)
    --   fatima-boutique   210 (womens-clothing 150, footwear 30, accessories 30)
    --   nasrin-home-goods 180 (furniture 70, kitchen 50, decor 60)
    (13, 70, 'audio', 'rahim-electronics'),
    (71, 108, 'accessories', 'karim-fashion'),
    (109, 137, 'accessories', 'fatima-boutique'),
    (138, 176, 'footwear', 'karim-fashion'),
    (177, 206, 'footwear', 'fatima-boutique'),
    (207, 275, 'furniture', 'nasrin-home-goods'),
    (276, 334, 'cameras', 'imran-gadgets'),
    (335, 393, 'decor', 'nasrin-home-goods'),
    (394, 482, 'phones', 'rahim-electronics'),
    (483, 571, 'laptops', 'rahim-electronics'),
    (572, 620, 'kitchen', 'nasrin-home-goods'),
    (621, 700, 'gadgets', 'imran-gadgets'),
    (701, 850, 'mens-clothing', 'karim-fashion'),
    (851, 1000, 'womens-clothing', 'fatima-boutique');

-- Colour variants per category. Each product combines one model with one colour
-- (and a size for clothing/footwear) so names stay unique and human-readable.
CREATE TEMP TABLE seed_colors (
    category_slug text NOT NULL,
    color_no      integer NOT NULL,
    color         text NOT NULL,
    PRIMARY KEY (category_slug, color_no)
);

INSERT INTO seed_colors (category_slug, color_no, color) VALUES
    ('phones', 1, 'Midnight Black'), ('phones', 2, 'Glacier Silver'), ('phones', 3, 'Ocean Blue'), ('phones', 4, 'Forest Green'), ('phones', 5, 'Sunset Gold'),
    ('laptops', 1, 'Space Grey'), ('laptops', 2, 'Silver'), ('laptops', 3, 'Midnight'), ('laptops', 4, 'Sand'), ('laptops', 5, 'Sky Blue'),
    ('audio', 1, 'Midnight Black'), ('audio', 2, 'Cloud White'), ('audio', 3, 'Navy Blue'), ('audio', 4, 'Sage Green'), ('audio', 5, 'Sunset Orange'),
    ('cameras', 1, 'Matte Black'), ('cameras', 2, 'Cream White'), ('cameras', 3, 'Mint Green'), ('cameras', 4, 'Ocean Blue'), ('cameras', 5, 'Blush Pink'),
    ('gadgets', 1, 'Matte Black'), ('gadgets', 2, 'Silver'), ('gadgets', 3, 'Navy'), ('gadgets', 4, 'Sage'), ('gadgets', 5, 'Coral'),
    ('mens-clothing', 1, 'Navy'), ('mens-clothing', 2, 'White'), ('mens-clothing', 3, 'Olive'), ('mens-clothing', 4, 'Burgundy'), ('mens-clothing', 5, 'Charcoal'), ('mens-clothing', 6, 'Sky Blue'),
    ('womens-clothing', 1, 'Rose'), ('womens-clothing', 2, 'Ivory'), ('womens-clothing', 3, 'Teal'), ('womens-clothing', 4, 'Mustard'), ('womens-clothing', 5, 'Lavender'), ('womens-clothing', 6, 'Black'),
    ('footwear', 1, 'White'), ('footwear', 2, 'Black'), ('footwear', 3, 'Tan'), ('footwear', 4, 'Navy'), ('footwear', 5, 'Grey'),
    ('accessories', 1, 'Black'), ('accessories', 2, 'Tan Brown'), ('accessories', 3, 'Charcoal'), ('accessories', 4, 'Navy'), ('accessories', 5, 'Olive'),
    ('furniture', 1, 'Oatmeal'), ('furniture', 2, 'Charcoal'), ('furniture', 3, 'Forest Green'), ('furniture', 4, 'Walnut'), ('furniture', 5, 'Ivory'),
    ('kitchen', 1, 'Cream'), ('kitchen', 2, 'Matte Black'), ('kitchen', 3, 'Sage'), ('kitchen', 4, 'Terracotta'), ('kitchen', 5, 'White'),
    ('decor', 1, 'Natural'), ('decor', 2, 'Matte Black'), ('decor', 3, 'Ivory'), ('decor', 4, 'Terracotta'), ('decor', 5, 'Sage');

CREATE TEMP TABLE seed_models (
    category_slug text NOT NULL,
    model_no      integer NOT NULL,
    base_name     text NOT NULL,
    blurb         text NOT NULL,
    price         numeric(10,2) NOT NULL,
    specs         jsonb NOT NULL,
    PRIMARY KEY (category_slug, model_no)
);

-- ─────────────────────────────────────────────
-- PHONES — 18 models x 5 colours = 90
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('phones', 1, 'Nexa Nova 5', 'A dependable 5G smartphone with a bright display and all-day battery.', 189.00, '{"brand":"Nexa","model":"Nova 5","type":"smartphone","storage_gb":64,"ram_gb":4,"battery_mah":5000,"screen_inches":6.5,"network":"5G","main_camera_mp":50}'),
    ('phones', 2, 'Nexa Nova 5 Pro', 'A sharper camera and faster charging for power users on the go.', 279.00, '{"brand":"Nexa","model":"Nova 5 Pro","type":"smartphone","storage_gb":128,"ram_gb":8,"battery_mah":5000,"screen_inches":6.7,"network":"5G","main_camera_mp":64}'),
    ('phones', 3, 'Nexa Nova 6', 'A balanced everyday phone with generous storage and a smooth 120Hz screen.', 349.00, '{"brand":"Nexa","model":"Nova 6","type":"smartphone","storage_gb":256,"ram_gb":8,"battery_mah":5200,"screen_inches":6.7,"network":"5G","main_camera_mp":50}'),
    ('phones', 4, 'Nexa Fold Mini', 'A pocketable foldable with a compact cover display and flagship cameras.', 799.00, '{"brand":"Nexa","model":"Fold Mini","type":"foldable smartphone","storage_gb":256,"ram_gb":12,"battery_mah":4800,"screen_inches":6.9,"network":"5G","main_camera_mp":50}'),
    ('phones', 5, 'Vertex A1', 'An affordable entry phone with a large screen and expandable storage.', 129.00, '{"brand":"Vertex","model":"A1","type":"smartphone","storage_gb":64,"ram_gb":4,"battery_mah":5000,"screen_inches":6.6,"network":"4G","main_camera_mp":50}'),
    ('phones', 6, 'Vertex A2', 'A reliable daily driver with clean software and two-day battery life.', 169.00, '{"brand":"Vertex","model":"A2","type":"smartphone","storage_gb":128,"ram_gb":6,"battery_mah":5000,"screen_inches":6.6,"network":"4G","main_camera_mp":50}'),
    ('phones', 7, 'Vertex X5', 'A mid-range 5G phone tuned for streaming and mobile gaming.', 219.00, '{"brand":"Vertex","model":"X5","type":"smartphone","storage_gb":128,"ram_gb":8,"battery_mah":5000,"screen_inches":6.5,"network":"5G","main_camera_mp":50}'),
    ('phones', 8, 'Vertex X5 Ultra', 'A flagship-class camera system paired with a bright AMOLED display.', 449.00, '{"brand":"Vertex","model":"X5 Ultra","type":"smartphone","storage_gb":256,"ram_gb":12,"battery_mah":5500,"screen_inches":6.8,"network":"5G","main_camera_mp":108}'),
    ('phones', 9, 'Lumi Lite 4', 'A compact budget phone for calls, messaging and light browsing.', 99.00, '{"brand":"Lumi","model":"Lite 4","type":"smartphone","storage_gb":64,"ram_gb":3,"battery_mah":4500,"screen_inches":6.5,"network":"4G","main_camera_mp":13}'),
    ('phones', 10, 'Lumi Note 8', 'A big-screen phone with a large battery for long commutes.', 149.00, '{"brand":"Lumi","model":"Note 8","type":"smartphone","storage_gb":128,"ram_gb":6,"battery_mah":5100,"screen_inches":6.7,"network":"4G","main_camera_mp":48}'),
    ('phones', 11, 'Lumi Prime 5G', 'A slim 5G handset with fast charging and a 64MP main camera.', 259.00, '{"brand":"Lumi","model":"Prime 5G","type":"smartphone","storage_gb":256,"ram_gb":8,"battery_mah":5000,"screen_inches":6.6,"network":"5G","main_camera_mp":64}'),
    ('phones', 12, 'Orbit Mini', 'A small one-handed phone that still lasts a full day.', 179.00, '{"brand":"Orbit","model":"Mini","type":"compact smartphone","storage_gb":128,"ram_gb":4,"battery_mah":4000,"screen_inches":5.4,"network":"4G","main_camera_mp":13}'),
    ('phones', 13, 'Orbit Pro', 'A responsive 5G phone with stereo speakers and a vivid OLED panel.', 329.00, '{"brand":"Orbit","model":"Pro","type":"smartphone","storage_gb":256,"ram_gb":8,"battery_mah":4800,"screen_inches":6.4,"network":"5G","main_camera_mp":50}'),
    ('phones', 14, 'Orbit Ultra', 'A premium handset with a periscope zoom camera and ceramic back.', 599.00, '{"brand":"Orbit","model":"Ultra","type":"smartphone","storage_gb":512,"ram_gb":12,"battery_mah":5000,"screen_inches":6.8,"network":"5G","main_camera_mp":108}'),
    ('phones', 15, 'Auralis Phone One', 'A clean, simple smartphone with a focus on battery endurance.', 199.00, '{"brand":"Auralis","model":"Phone One","type":"smartphone","storage_gb":128,"ram_gb":8,"battery_mah":5000,"screen_inches":6.5,"network":"4G","main_camera_mp":50}'),
    ('phones', 16, 'Auralis Phone Two', 'An updated everyday phone with faster charging and more storage.', 249.00, '{"brand":"Auralis","model":"Phone Two","type":"smartphone","storage_gb":256,"ram_gb":8,"battery_mah":5200,"screen_inches":6.7,"network":"4G","main_camera_mp":50}'),
    ('phones', 17, 'Cedar C1', 'A no-frills starter smartphone with a bright 90Hz screen.', 109.00, '{"brand":"Cedar","model":"C1","type":"smartphone","storage_gb":64,"ram_gb":4,"battery_mah":5000,"screen_inches":6.5,"network":"4G","main_camera_mp":13}'),
    ('phones', 18, 'Cedar C2 Plus', 'A budget-friendly phone with dual SIM and a large battery.', 159.00, '{"brand":"Cedar","model":"C2 Plus","type":"smartphone","storage_gb":128,"ram_gb":6,"battery_mah":5200,"screen_inches":6.7,"network":"4G","main_camera_mp":50}');

-- ─────────────────────────────────────────────
-- LAPTOPS — 18 models x 5 colours = 90
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('laptops', 1, 'Nexa Book Air 13', 'A light everyday notebook with a fanless design and long battery life.', 399.00, '{"brand":"Nexa","model":"Book Air 13","type":"laptop","cpu":"Intel Core i3-1215U","ram_gb":8,"storage_gb":256,"screen_inches":13.3,"gpu":"Intel UHD Graphics","os":"Windows 11 Home","weight_kg":1.25}'),
    ('laptops', 2, 'Nexa Book Air 14', 'A thin all-rounder with a backlit keyboard and fast SSD.', 549.00, '{"brand":"Nexa","model":"Book Air 14","type":"laptop","cpu":"Intel Core i5-1235U","ram_gb":8,"storage_gb":512,"screen_inches":14.0,"gpu":"Intel Iris Xe","os":"Windows 11 Home","weight_kg":1.4}'),
    ('laptops', 3, 'Nexa Book Pro 14', 'A capable work laptop with 16GB memory and a colour-accurate display.', 749.00, '{"brand":"Nexa","model":"Book Pro 14","type":"laptop","cpu":"Intel Core i5-1335U","ram_gb":16,"storage_gb":512,"screen_inches":14.0,"gpu":"Intel Iris Xe","os":"Windows 11 Home","weight_kg":1.35}'),
    ('laptops', 4, 'Nexa Book Pro 16', 'A larger creator notebook with a dedicated GPU and 1TB storage.', 1099.00, '{"brand":"Nexa","model":"Book Pro 16","type":"laptop","cpu":"Intel Core i7-1360P","ram_gb":16,"storage_gb":1024,"screen_inches":16.0,"gpu":"NVIDIA GeForce RTX 3050","os":"Windows 11 Pro","weight_kg":1.9}'),
    ('laptops', 5, 'Vertex Slim 13', 'A portable AMD-powered laptop for study and travel.', 529.00, '{"brand":"Vertex","model":"Slim 13","type":"laptop","cpu":"AMD Ryzen 5 7530U","ram_gb":8,"storage_gb":512,"screen_inches":13.3,"gpu":"AMD Radeon Graphics","os":"Windows 11 Home","weight_kg":1.2}'),
    ('laptops', 6, 'Vertex Slim 14', 'A balanced slim laptop with 16GB memory for multitasking.', 679.00, '{"brand":"Vertex","model":"Slim 14","type":"laptop","cpu":"AMD Ryzen 7 7730U","ram_gb":16,"storage_gb":512,"screen_inches":14.0,"gpu":"AMD Radeon Graphics","os":"Windows 11 Home","weight_kg":1.35}'),
    ('laptops', 7, 'Vertex Creator 15', 'A colourful OLED display and RTX graphics for design and editing.', 1199.00, '{"brand":"Vertex","model":"Creator 15","type":"laptop","cpu":"AMD Ryzen 7 7840HS","ram_gb":16,"storage_gb":1024,"screen_inches":15.6,"gpu":"NVIDIA GeForce RTX 4060","os":"Windows 11 Pro","weight_kg":1.85}'),
    ('laptops', 8, 'Vertex Gaming 16', 'A high-refresh gaming laptop with a powerful GPU and vapour cooling.', 1599.00, '{"brand":"Vertex","model":"Gaming 16","type":"gaming laptop","cpu":"AMD Ryzen 9 7940HS","ram_gb":32,"storage_gb":1024,"screen_inches":16.0,"gpu":"NVIDIA GeForce RTX 4070","os":"Windows 11 Pro","weight_kg":2.2}'),
    ('laptops', 9, 'Lumi Note 14', 'A dependable office laptop with a comfortable keyboard and 16GB RAM.', 599.00, '{"brand":"Lumi","model":"Note 14","type":"laptop","cpu":"Intel Core i5-1240P","ram_gb":16,"storage_gb":512,"screen_inches":14.0,"gpu":"Intel Iris Xe","os":"Windows 11 Home","weight_kg":1.4}'),
    ('laptops', 10, 'Lumi Note 15', 'A roomy 15.6-inch notebook for spreadsheets and video calls.', 749.00, '{"brand":"Lumi","model":"Note 15","type":"laptop","cpu":"Intel Core i7-1255U","ram_gb":16,"storage_gb":512,"screen_inches":15.6,"gpu":"Intel Iris Xe","os":"Windows 11 Home","weight_kg":1.6}'),
    ('laptops', 11, 'Auralis Work 14', 'A business-ready laptop with a fingerprint reader and aluminium chassis.', 629.00, '{"brand":"Auralis","model":"Work 14","type":"laptop","cpu":"Intel Core i5-1335U","ram_gb":16,"storage_gb":256,"screen_inches":14.0,"gpu":"Intel Iris Xe","os":"Windows 11 Pro","weight_kg":1.45}'),
    ('laptops', 12, 'Auralis Work 15', 'A spacious 15.6-inch work laptop with a full-size number pad.', 829.00, '{"brand":"Auralis","model":"Work 15","type":"laptop","cpu":"Intel Core i7-1355U","ram_gb":16,"storage_gb":512,"screen_inches":15.6,"gpu":"Intel Iris Xe","os":"Windows 11 Pro","weight_kg":1.65}'),
    ('laptops', 13, 'Orbit Chrome 11', 'A compact cloud-first laptop that boots in seconds.', 199.00, '{"brand":"Orbit","model":"Chrome 11","type":"chromebook","cpu":"MediaTek Kompanio 520","ram_gb":4,"storage_gb":64,"screen_inches":11.6,"gpu":"ARM Mali-G52","os":"ChromeOS","weight_kg":1.1}'),
    ('laptops', 14, 'Orbit Chrome 14', 'A larger Chromebook for web apps with a full HD screen.', 299.00, '{"brand":"Orbit","model":"Chrome 14","type":"chromebook","cpu":"Intel N100","ram_gb":8,"storage_gb":128,"screen_inches":14.0,"gpu":"Intel UHD Graphics","os":"ChromeOS","weight_kg":1.3}'),
    ('laptops', 15, 'Cedar Essential 14', 'A simple entry laptop for documents, email and streaming.', 249.00, '{"brand":"Cedar","model":"Essential 14","type":"laptop","cpu":"Intel Celeron N4500","ram_gb":4,"storage_gb":128,"screen_inches":14.0,"gpu":"Intel UHD Graphics","os":"Windows 11 Home","weight_kg":1.4}'),
    ('laptops', 16, 'Cedar Office 15', 'An affordable 15.6-inch laptop with room for everyday tasks.', 379.00, '{"brand":"Cedar","model":"Office 15","type":"laptop","cpu":"Intel Core i3-N305","ram_gb":8,"storage_gb":256,"screen_inches":15.6,"gpu":"Intel UHD Graphics","os":"Windows 11 Home","weight_kg":1.6}'),
    ('laptops', 17, 'Meghna EduBook 11', 'A rugged small laptop built for students and basic coursework.', 179.00, '{"brand":"Meghna","model":"EduBook 11","type":"laptop","cpu":"Intel Celeron N4020","ram_gb":4,"storage_gb":64,"screen_inches":11.6,"gpu":"Intel UHD Graphics","os":"Windows 11 Home","weight_kg":1.2}'),
    ('laptops', 18, 'Meghna Study 14', 'A budget 14-inch laptop with an AMD processor for daily study.', 329.00, '{"brand":"Meghna","model":"Study 14","type":"laptop","cpu":"AMD Ryzen 3 7320U","ram_gb":8,"storage_gb":256,"screen_inches":14.0,"gpu":"AMD Radeon Graphics","os":"Windows 11 Home","weight_kg":1.35}');

-- ─────────────────────────────────────────────
-- AUDIO — 12 models x 5 colours = 60 (Rahim Electronics)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('audio', 1, 'Auralis Wave Over-Ear', 'Plush over-ear headphones with active noise cancelling for long listening sessions.', 79.00, '{"brand":"Auralis","model":"Wave","type":"over-ear headphones","connectivity":"Bluetooth 5.3 + 3.5mm","battery_hours":40,"noise_cancelling":true,"weight_g":250}'),
    ('audio', 2, 'Auralis Pulse Earbuds', 'Compact true wireless earbuds with transparency mode and a pocketable charging case.', 59.00, '{"brand":"Auralis","model":"Pulse","type":"true wireless earbuds","connectivity":"Bluetooth 5.3","battery_hours":24,"noise_cancelling":true,"weight_g":48}'),
    ('audio', 3, 'Auralis Go Speaker', 'A punchy travel speaker with 12 hours of playback and IPX5 water resistance.', 45.00, '{"brand":"Auralis","model":"Go","type":"portable speaker","connectivity":"Bluetooth 5.2","battery_hours":12,"noise_cancelling":false,"water_resistance":"IPX5","weight_g":460}'),
    ('audio', 4, 'Auralis Home Mini', 'A compact smart speaker for music, timers and voice control at home.', 65.00, '{"brand":"Auralis","model":"Home Mini","type":"smart speaker","connectivity":"Wi-Fi + Bluetooth","power_source":"AC adapter","weight_g":620}'),
    ('audio', 5, 'Vertex Buds Air', 'Lightweight daily earbuds with touch controls and a low-latency game mode.', 29.00, '{"brand":"Vertex","model":"Buds Air","type":"true wireless earbuds","connectivity":"Bluetooth 5.2","battery_hours":20,"noise_cancelling":false,"weight_g":42}'),
    ('audio', 6, 'Vertex Soundbar 210', 'A room-filling 2.1 channel soundbar for films, sport and music nights.', 129.00, '{"brand":"Vertex","model":"Soundbar 210","type":"soundbar","connectivity":"Bluetooth 5.0 + HDMI ARC + optical","power_source":"AC adapter","channels":"2.1","weight_g":2100}'),
    ('audio', 7, 'Lumi Bass Headphones', 'Warm-sounding wireless headphones with soft ear cushions and a folding headband.', 49.00, '{"brand":"Lumi","model":"Bass","type":"over-ear headphones","connectivity":"Bluetooth 5.0 + 3.5mm","battery_hours":30,"noise_cancelling":false,"weight_g":210}'),
    ('audio', 8, 'Lumi Roam Speaker', 'A small clip-on speaker with a carabiner loop for bags and bikes.', 25.00, '{"brand":"Lumi","model":"Roam","type":"portable speaker","connectivity":"Bluetooth 5.1","battery_hours":8,"noise_cancelling":false,"water_resistance":"IPX4","weight_g":320}'),
    ('audio', 9, 'Orbit Studio Headset', 'Detailed studio-tuned headphones with hybrid noise cancelling and USB-C charging.', 119.00, '{"brand":"Orbit","model":"Studio Pro","type":"over-ear headphones","connectivity":"Bluetooth 5.3 + USB-C","battery_hours":45,"noise_cancelling":true,"weight_g":265}'),
    ('audio', 10, 'Orbit Clip Speaker', 'A rugged pocket speaker that floats and shrugs off dust and splashes.', 35.00, '{"brand":"Orbit","model":"Clip","type":"portable speaker","connectivity":"Bluetooth 5.2","battery_hours":10,"noise_cancelling":false,"water_resistance":"IP67","weight_g":180}'),
    ('audio', 11, 'Cedar Neckband', 'A flexible neckband headset with magnetic earbuds for calls on the move.', 39.00, '{"brand":"Cedar","model":"NB-200","type":"wireless neckband earbuds","connectivity":"Bluetooth 5.1","battery_hours":18,"noise_cancelling":false,"weight_g":38}'),
    ('audio', 12, 'Cedar Desk Speaker', 'A compact USB-C desktop speaker for clear calls and casual listening.', 54.00, '{"brand":"Cedar","model":"DS-10","type":"desktop speaker","connectivity":"USB-C + Bluetooth","battery_hours":6,"noise_cancelling":false,"weight_g":280}');

-- ─────────────────────────────────────────────
-- CAMERAS — 12 models x 5 colours = 60 (Imran Gadgets)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('cameras', 1, 'Snapwell Pop Instant', 'A cheerful instant camera that prints credit-card-sized photos in seconds.', 79.00, '{"brand":"Snapwell","model":"Pop","type":"instant camera","megapixels":4.5,"zoom":"Fixed 60mm","sensor":"Instant film","video":"None","connectivity":"Bluetooth","film_format":"Mini instant film","weight_g":310}'),
    ('cameras', 2, 'Snapwell Retro 90', 'A retro-styled instant camera with a selfie mirror and wider prints.', 119.00, '{"brand":"Snapwell","model":"Retro 90","type":"instant camera","megapixels":4.5,"zoom":"Fixed 60mm","sensor":"Instant film","video":"None","connectivity":"None","film_format":"Wide instant film","weight_g":520}'),
    ('cameras', 3, 'Snapwell Pocket 4K', 'A tiny action camera with electronic stabilisation and a waterproof case.', 149.00, '{"brand":"Snapwell","model":"Pocket 4K","type":"action camera","megapixels":20,"zoom":"Digital","sensor":"1/2.3-inch CMOS","video":"4K/30fps","connectivity":"Wi-Fi + Bluetooth","weight_g":95}'),
    ('cameras', 4, 'Snapwell Travel Zoom', 'A pocket travel camera with a 20x optical zoom and one-inch sensor.', 349.00, '{"brand":"Snapwell","model":"TZ-20","type":"compact camera","megapixels":20,"zoom":"20x optical","sensor":"1-inch CMOS","video":"4K/30fps","connectivity":"Wi-Fi","weight_g":320}'),
    ('cameras', 5, 'Vertex Cam M50', 'An entry mirrorless camera with a comfortable grip and sharp APS-C sensor.', 699.00, '{"brand":"Vertex","model":"M50","type":"mirrorless camera","megapixels":24,"zoom":"Interchangeable lens","sensor":"APS-C CMOS","video":"4K/30fps","connectivity":"Wi-Fi + Bluetooth","weight_g":390}'),
    ('cameras', 6, 'Vertex Cam M50 II', 'An upgraded mirrorless body with faster autofocus and 4K60 video.', 899.00, '{"brand":"Vertex","model":"M50 II","type":"mirrorless camera","megapixels":33,"zoom":"Interchangeable lens","sensor":"APS-C CMOS","video":"4K/60fps","connectivity":"Wi-Fi + Bluetooth","weight_g":405}'),
    ('cameras', 7, 'Vertex Action 5', 'A rugged 5K action camera with dual screens for vlogging and sport.', 299.00, '{"brand":"Vertex","model":"Action 5","type":"action camera","megapixels":27,"zoom":"Digital","sensor":"1/1.7-inch CMOS","video":"5K/30fps","connectivity":"Wi-Fi + Bluetooth","weight_g":145}'),
    ('cameras', 8, 'Lumi Instant Mini', 'A lightweight instant camera with automatic exposure for parties and gifts.', 69.00, '{"brand":"Lumi","model":"Mini","type":"instant camera","megapixels":4.5,"zoom":"Fixed 60mm","sensor":"Instant film","video":"None","connectivity":"None","film_format":"Mini instant film","weight_g":290}'),
    ('cameras', 9, 'Lumi Vlog Cam', 'A flip-screen vlogging camera with a built-in stereo microphone.', 229.00, '{"brand":"Lumi","model":"Vlog 1","type":"vlogging camera","megapixels":12,"zoom":"18x optical","sensor":"1/2.5-inch CMOS","video":"4K/30fps","connectivity":"Wi-Fi","weight_g":280}'),
    ('cameras', 10, 'Orbit Kids Cam', 'A drop-resistant starter camera that makes photography fun for children.', 35.00, '{"brand":"Orbit","model":"K1","type":"kids camera","megapixels":5,"zoom":"Digital","sensor":"1/4-inch CMOS","video":"1080p","connectivity":"None","weight_g":120}'),
    ('cameras', 11, 'Orbit Dash Cam', 'A wide-angle dash camera with loop recording and night vision.', 89.00, '{"brand":"Orbit","model":"D2","type":"dash camera","megapixels":4,"zoom":"140-degree wide","sensor":"1/2.7-inch CMOS","video":"1440p","connectivity":"Wi-Fi","weight_g":110}'),
    ('cameras', 12, 'Cedar Cam 360', 'A dual-lens 360 camera that captures immersive video in every direction.', 399.00, '{"brand":"Cedar","model":"C360","type":"360 camera","megapixels":18,"zoom":"360-degree lens","sensor":"Dual 1/2.3-inch CMOS","video":"5.7K/30fps","connectivity":"Wi-Fi + Bluetooth","weight_g":170}');

-- ─────────────────────────────────────────────
-- GADGETS — 16 models x 5 colours = 80 (Imran Gadgets)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('gadgets', 1, 'Nexa Watch S2', 'A bright AMOLED smartwatch with heart-rate tracking and a week of battery.', 129.00, '{"brand":"Nexa","model":"Watch S2","type":"smartwatch","display":"1.43-inch AMOLED","connectivity":"Bluetooth 5.2","battery_hours":168,"water_resistance":"5 ATM","weight_g":45}'),
    ('gadgets', 2, 'Nexa Band 6', 'A slim fitness band that tracks sleep, steps and SpO2 for two weeks per charge.', 49.00, '{"brand":"Nexa","model":"Band 6","type":"fitness tracker","display":"1.1-inch AMOLED","connectivity":"Bluetooth 5.1","battery_hours":336,"water_resistance":"5 ATM","weight_g":24}'),
    ('gadgets', 3, 'Vertex Watch GT', 'A round stainless-steel smartwatch with GPS and 40 sport modes.', 189.00, '{"brand":"Vertex","model":"Watch GT","type":"smartwatch","display":"1.39-inch AMOLED","connectivity":"Bluetooth 5.3","battery_hours":336,"water_resistance":"5 ATM","weight_g":38}'),
    ('gadgets', 4, 'Vertex Track Tag', 'A coin-sized Bluetooth tracker for keys, bags and luggage.', 25.00, '{"brand":"Vertex","model":"Tag","type":"bluetooth tracker","connectivity":"Bluetooth 5.2","battery_life":"12 months","weight_g":9}'),
    ('gadgets', 5, 'Lumi Power 10K', 'A pocket power bank with 22.5W fast charging and a built-in USB-C cable.', 29.00, '{"brand":"Lumi","model":"P10","type":"power bank","connectivity":"USB-C + USB-A","capacity_mah":10000,"output_w":22.5,"weight_g":210}'),
    ('gadgets', 6, 'Lumi Power 20K', 'A high-capacity power bank that can charge a laptop at up to 65W.', 55.00, '{"brand":"Lumi","model":"P20","type":"power bank","connectivity":"USB-C + USB-A","capacity_mah":20000,"output_w":65,"weight_g":420}'),
    ('gadgets', 7, 'Lumi Mag Dock', 'A slim magnetic wireless charging pad for desks and bedside tables.', 39.00, '{"brand":"Lumi","model":"Mag 3","type":"wireless charging pad","connectivity":"Qi2","output_w":15,"power_source":"USB-C","weight_g":120}'),
    ('gadgets', 8, 'Orbit Mini Projector', 'A portable 720p projector for movie nights and presentations anywhere.', 179.00, '{"brand":"Orbit","model":"Pico","type":"portable projector","connectivity":"Wi-Fi + Bluetooth + HDMI","resolution":"720p","brightness_lumens":300,"battery_hours":2.5,"weight_g":480}'),
    ('gadgets', 9, 'Orbit Mechanical Keyboard', 'A hot-swappable tenkeyless mechanical keyboard with wireless pairing.', 69.00, '{"brand":"Orbit","model":"K87","type":"mechanical keyboard","connectivity":"USB-C + Bluetooth","layout":"87-key TKL","switches":"Hot-swap brown","battery_hours":80,"weight_g":780}'),
    ('gadgets', 10, 'Orbit Wireless Mouse', 'A lightweight ergonomic mouse with adjustable DPI and silent clicks.', 29.00, '{"brand":"Orbit","model":"M2","type":"wireless mouse","connectivity":"Bluetooth + 2.4GHz","dpi":4000,"battery_hours":70,"weight_g":85}'),
    ('gadgets', 11, 'Orbit Desk Hub', 'A seven-port USB-C hub that adds HDMI, card readers and fast charging.', 45.00, '{"brand":"Orbit","model":"H7","type":"usb-c hub","connectivity":"USB-C","ports":"7-in-1 (HDMI, 2x USB-A, SD, microSD, PD)","weight_g":110}'),
    ('gadgets', 12, 'Auralis Smart Clock', 'A bedside smart clock with gentle wake-up sounds and a dimmable LED display.', 35.00, '{"brand":"Auralis","model":"Clock 1","type":"smart alarm clock","connectivity":"Wi-Fi + Bluetooth","display":"LED","power_source":"USB-C","weight_g":340}'),
    ('gadgets', 13, 'Cedar E-Reader', 'A glare-free e-ink reader with a warm front light and weeks of battery life.', 119.00, '{"brand":"Cedar","model":"Page 6","type":"e-reader","connectivity":"Wi-Fi","screen_inches":6.0,"storage_gb":16,"battery_hours":600,"weight_g":158}'),
    ('gadgets', 14, 'Cedar Webcam 1080', 'A full HD webcam with auto light correction for clear video calls.', 27.00, '{"brand":"Cedar","model":"Cam 1080","type":"webcam","connectivity":"USB-A","video":"1080p/30fps","field_of_view":"90 degrees","weight_g":95}'),
    ('gadgets', 15, 'Snapwell Gimbal 3', 'A three-axis phone gimbal with subject tracking for smooth mobile video.', 89.00, '{"brand":"Snapwell","model":"G3","type":"phone gimbal","connectivity":"Bluetooth 5.1","battery_hours":10,"payload_g":260,"weight_g":360}'),
    ('gadgets', 16, 'Snapwell Tripod 2', 'A compact aluminium travel tripod with a detachable Bluetooth shutter remote.', 49.00, '{"brand":"Snapwell","model":"T2","type":"travel tripod","connectivity":"Bluetooth remote","material":"Aluminium","max_height_cm":160,"weight_g":650}');

-- ─────────────────────────────────────────────
-- FURNITURE — 14 models x 5 colours = 70 (Nasrin Home Goods)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('furniture', 1, 'Nordic Accent Chair', 'A curved accent chair with a solid oak frame and soft boucle upholstery.', 219.00, '{"brand":"Hearthwood","type":"accent chair","material":"Boucle fabric","frame_material":"Oak","dimensions":"72 x 76 x 80 cm","weight_kg":11.5,"assembly_required":true}'),
    ('furniture', 2, 'Rocking Chair', 'A gentle bentwood rocker that brings a calm reading corner to life.', 189.00, '{"brand":"Hearthwood","type":"rocking chair","material":"Bentwood","frame_material":"Oak","dimensions":"68 x 90 x 98 cm","weight_kg":9.8,"assembly_required":true}'),
    ('furniture', 3, '3-Seater Linen Sofa', 'A deep three-seater sofa in breathable linen weave with removable covers.', 749.00, '{"brand":"Hearthwood","type":"sofa","material":"Linen weave","frame_material":"Kiln-dried pine","dimensions":"210 x 88 x 84 cm","weight_kg":46.0,"assembly_required":true}'),
    ('furniture', 4, 'Two-Seater Loveseat', 'A compact loveseat with plush chenille cushions and tapered wooden legs.', 519.00, '{"brand":"Oak & Alder","type":"loveseat","material":"Chenille fabric","frame_material":"Rubberwood","dimensions":"156 x 86 x 82 cm","weight_kg":34.0,"assembly_required":true}'),
    ('furniture', 5, 'Round Oak Coffee Table', 'A minimal round coffee table with a lower shelf for books and trays.', 229.00, '{"brand":"Hearthwood","type":"coffee table","material":"Solid oak","dimensions":"90 x 90 x 42 cm","weight_kg":18.0,"assembly_required":true}'),
    ('furniture', 6, 'Study Writing Desk', 'A sturdy writing desk with two drawers and a cable tidy at the back.', 279.00, '{"brand":"Oak & Alder","type":"desk","material":"Mango wood","dimensions":"120 x 60 x 75 cm","weight_kg":22.5,"assembly_required":true}'),
    ('furniture', 7, 'Dining Table 6-Seater', 'A generous six-seater dining table with a matte, heat-resistant finish.', 649.00, '{"brand":"Hearthwood","type":"dining table","material":"Solid sheesham","dimensions":"180 x 90 x 76 cm","weight_kg":42.0,"assembly_required":true}'),
    ('furniture', 8, 'Dining Chair Set of 2', 'Two solid beech dining chairs with curved backs and upholstered seats.', 179.00, '{"brand":"Hearthwood","type":"dining chair","material":"Solid beech","dimensions":"46 x 52 x 84 cm","weight_kg":6.4,"assembly_required":true}'),
    ('furniture', 9, '5-Tier Bookshelf', 'A tall open bookshelf with five shelves for books, plants and decor.', 159.00, '{"brand":"Oak & Alder","type":"bookshelf","material":"Engineered wood","dimensions":"80 x 30 x 180 cm","weight_kg":28.0,"assembly_required":true}'),
    ('furniture', 10, '4-Drawer Chest', 'A bedroom chest with four smooth-gliding drawers and oak veneer fronts.', 329.00, '{"brand":"Oak & Alder","type":"drawer chest","material":"Engineered wood and oak veneer","dimensions":"90 x 45 x 110 cm","weight_kg":36.0,"assembly_required":true}'),
    ('furniture', 11, 'Queen Bed Frame', 'A solid acacia platform bed frame with a slatted base and no box spring needed.', 699.00, '{"brand":"Hearthwood","type":"bed frame","material":"Solid acacia","dimensions":"160 x 210 x 100 cm","weight_kg":48.0,"assembly_required":true}'),
    ('furniture', 12, 'Upholstered Storage Ottoman', 'A velvet ottoman with a lift-off lid that hides blankets and board games.', 89.00, '{"brand":"Oak & Alder","type":"ottoman","material":"Velvet fabric","dimensions":"60 x 60 x 42 cm","weight_kg":7.5,"assembly_required":false}'),
    ('furniture', 13, 'Bar Stool Set of 2', 'Two counter-height stools with footrests and a mixed wood and metal finish.', 139.00, '{"brand":"Oak & Alder","type":"bar stool","material":"Metal and mango wood","dimensions":"40 x 42 x 75 cm","weight_kg":5.2,"assembly_required":true}'),
    ('furniture', 14, 'Shoe Rack Bench', 'A bamboo entryway bench with a slatted shoe rack underneath.', 69.00, '{"brand":"Oak & Alder","type":"shoe rack bench","material":"Bamboo","dimensions":"90 x 30 x 45 cm","weight_kg":5.8,"assembly_required":true}');

-- ─────────────────────────────────────────────
-- KITCHEN & DINING — 10 models x 5 colours = 50 (Nasrin Home Goods)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('kitchen', 1, 'Stoneware Dinner Plates Set of 4', 'Four hand-glazed dinner plates with a speckled finish for everyday meals.', 42.00, '{"brand":"Kiln & Clay","type":"dinner plates","material":"Stoneware","set_pieces":4,"dimensions":"27 cm diameter","weight_kg":3.2,"dishwasher_safe":true,"microwave_safe":true}'),
    ('kitchen', 2, 'Stoneware Side Plates Set of 4', 'Four matching side plates for starters, toast and desserts.', 32.00, '{"brand":"Kiln & Clay","type":"side plates","material":"Stoneware","set_pieces":4,"dimensions":"20 cm diameter","weight_kg":2.1,"dishwasher_safe":true,"microwave_safe":true}'),
    ('kitchen', 3, 'Glazed Pasta Bowls Set of 4', 'Deep, wide bowls that hold pasta, noodles and grain salads comfortably.', 38.00, '{"brand":"Kiln & Clay","type":"pasta bowls","material":"Stoneware","set_pieces":4,"dimensions":"22 cm diameter","weight_kg":2.8,"dishwasher_safe":true,"microwave_safe":true}'),
    ('kitchen', 4, 'Insulated Steel Water Bottle 1L', 'A double-wall bottle that keeps drinks cold for a full day of errands.', 28.00, '{"brand":"Verdant","type":"water bottle","material":"18/8 stainless steel","capacity_ml":1000,"dimensions":"28 x 8 cm","weight_kg":0.42,"insulated":true,"keeps_cold_hours":24}'),
    ('kitchen', 5, 'Glass Bottle with Sleeve 750ml', 'A lightweight borosilicate bottle with a protective silicone sleeve.', 22.00, '{"brand":"Verdant","type":"water bottle","material":"Borosilicate glass, silicone sleeve","capacity_ml":750,"dimensions":"26 x 7.5 cm","weight_kg":0.35,"insulated":false}'),
    ('kitchen', 6, 'Non-Stick Frying Pan 26cm', 'A forged aluminium pan with a tri-layer non-stick coating and stay-cool handle.', 36.00, '{"brand":"Copper Lane","type":"frying pan","material":"Forged aluminium","dimensions":"26 cm diameter x 6 cm","diameter_cm":26,"compatible_stoves":"Gas, electric, induction","weight_kg":0.95,"dishwasher_safe":false}'),
    ('kitchen', 7, 'Stainless Steel Saucepan 18cm', 'A tri-ply saucepan with an oven-safe lid for sauces, rice and soups.', 44.00, '{"brand":"Copper Lane","type":"saucepan","material":"Tri-ply stainless steel","dimensions":"18 cm diameter x 16 cm","diameter_cm":18,"capacity_litres":2.5,"compatible_stoves":"All stovetops","weight_kg":1.1,"dishwasher_safe":true}'),
    ('kitchen', 8, 'Cast Iron Dutch Oven 4L', 'An enamelled cast iron pot for slow braises, bread and one-pot dinners.', 79.00, '{"brand":"Copper Lane","type":"dutch oven","material":"Enamelled cast iron","dimensions":"24 cm diameter x 18 cm","capacity_litres":4,"diameter_cm":24,"compatible_stoves":"All stovetops including induction","weight_kg":4.4,"dishwasher_safe":false}'),
    ('kitchen', 9, 'Electric Pour-Over Kettle 1L', 'A gooseneck kettle with variable temperature control for pour-over coffee.', 58.00, '{"brand":"Verdant","type":"electric kettle","material":"Stainless steel","dimensions":"28 x 18 x 22 cm","capacity_litres":1,"wattage_w":1200,"temperature_control":true,"weight_kg":1.05}'),
    ('kitchen', 10, 'Bamboo Serving Tray', 'A lightweight bamboo tray with cut-out handles for breakfast in bed.', 24.00, '{"brand":"Kiln & Clay","type":"serving tray","material":"Bamboo","dimensions":"45 x 30 x 4 cm","weight_kg":0.9,"dishwasher_safe":false}');

-- ─────────────────────────────────────────────
-- DECOR & LIGHTING — 12 models x 5 colours = 60 (Nasrin Home Goods)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('decor', 1, 'Ceramic Table Vase', 'A sculptural stoneware vase for fresh stems or dried pampas.', 32.00, '{"brand":"Verdant","type":"vase","material":"Stoneware","dimensions":"12 x 12 x 28 cm","weight_kg":0.9,"watertight":true}'),
    ('decor', 2, 'Terracotta Planter with Saucer', 'A breathable terracotta pot with a matching saucer for indoor herbs.', 18.00, '{"brand":"Verdant","type":"planter","material":"Terracotta","dimensions":"16 x 16 x 14 cm","weight_kg":1.2,"drainage_hole":true}'),
    ('decor', 3, 'Handwoven Jute Rug 120x180', 'A hard-wearing flatweave rug that adds natural texture to living rooms.', 89.00, '{"brand":"Verdant","type":"rug","material":"Jute","dimensions":"120 x 180 cm","weight_kg":3.8,"shape":"rectangular"}'),
    ('decor', 4, 'Tufted Cotton Cushion Cover', 'A soft tufted cushion cover with a hidden zip for sofas and beds.', 16.00, '{"brand":"Aster Row","type":"cushion cover","material":"Cotton","dimensions":"45 x 45 cm","weight_kg":0.25,"closure":"Hidden zip"}'),
    ('decor', 5, 'Velvet Cushion Cover', 'A plush velvet cover that adds a rich pop of colour to any seat.', 22.00, '{"brand":"Aster Row","type":"cushion cover","material":"Velvet","dimensions":"45 x 45 cm","weight_kg":0.3,"closure":"Hidden zip"}'),
    ('decor', 6, 'Woven Wall Hanging', 'A hand-loomed wall hanging with a wooden dowel, ready to hang.', 38.00, '{"brand":"Verdant","type":"wall hanging","material":"Cotton and wool","dimensions":"60 x 90 cm","weight_kg":0.7}'),
    ('decor', 7, 'Round Wall Mirror 60cm', 'A round mirror with a slim mango wood frame that brightens small rooms.', 94.00, '{"brand":"Oak & Alder","type":"wall mirror","material":"Mango wood and glass","dimensions":"60 x 60 x 3 cm","weight_kg":4.2,"mounting":"Wall brackets included"}'),
    ('decor', 8, 'Ribbed Ceramic Planter', 'A ribbed stoneware planter for succulents and leafy houseplants.', 24.00, '{"brand":"Kiln & Clay","type":"planter","material":"Stoneware","dimensions":"14 x 14 x 16 cm","weight_kg":1.0,"drainage_hole":false}'),
    ('decor', 9, 'Scented Soy Candle', 'A hand-poured soy candle with warm cedar and vanilla notes.', 19.00, '{"brand":"Verdant","type":"candle","material":"Soy wax in glass jar","dimensions":"9 x 9 x 10 cm","weight_g":320,"burn_time_hours":45}'),
    ('decor', 10, 'Rattan Pendant Shade', 'A woven rattan shade that casts soft patterned light over a dining table.', 54.00, '{"brand":"Oak & Alder","type":"pendant shade","material":"Rattan","dimensions":"40 x 40 x 28 cm","weight_kg":0.9,"bulb_included":false}'),
    ('decor', 11, 'Aroma Diffuser 300ml', 'A quiet ultrasonic diffuser with a seven-colour mood light and auto shut-off.', 34.00, '{"brand":"Lumen Studio","type":"aroma diffuser","material":"Ceramic and plastic","dimensions":"12 x 12 x 16 cm","capacity_ml":300,"runtime_hours":8,"power_source":"USB-C","weight_g":360}'),
    ('decor', 12, 'LED Strip Light 5m', 'A flexible warm-white LED strip with adhesive backing for shelves and desks.', 21.00, '{"brand":"Lumen Studio","type":"led strip light","material":"Silicone and copper","dimensions":"5 m x 8 mm","length_m":5,"power_source":"USB-A","color_temperature":"Warm white","weight_g":180}');

-- ─────────────────────────────────────────────
-- MEN'S CLOTHING — 25 models x 6 colours = 150 (Karim Fashion House)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('mens-clothing', 1, 'Oxford Cotton Shirt', 'A breathable button-down shirt that moves easily from office to dinner.', 38.00, '{"brand":"Atelier Dhaka","type":"shirt","material":"100% cotton oxford","fit":"Slim fit","collar":"Button-down"}'),
    ('mens-clothing', 2, 'Linen Casual Shirt', 'An airy linen shirt with a relaxed collar for warm afternoons.', 44.00, '{"brand":"Atelier Dhaka","type":"shirt","material":"100% European linen","fit":"Regular fit","collar":"Camp"}'),
    ('mens-clothing', 3, 'Check Flannel Shirt', 'A brushed flannel shirt with a soft hand feel and chest pocket.', 39.00, '{"brand":"Riverside Supply","type":"shirt","material":"Brushed cotton flannel","fit":"Regular fit","pattern":"Check"}'),
    ('mens-clothing', 4, 'Denim Western Shirt', 'A mid-weight denim shirt with snap buttons and a classic western yoke.', 49.00, '{"brand":"Riverside Supply","type":"shirt","material":"10 oz denim","fit":"Relaxed fit","pattern":"Solid"}'),
    ('mens-clothing', 5, 'Pima Crew Tee', 'A super-soft crew neck tee made from long-staple Pima cotton.', 19.00, '{"brand":"Nordwear","type":"t-shirt","material":"Pima cotton","fit":"Regular fit","neckline":"Crew neck"}'),
    ('mens-clothing', 6, 'Heavyweight Pocket Tee', 'A structured 220 gsm tee with a chest pocket that holds its shape.', 24.00, '{"brand":"Nordwear","type":"t-shirt","material":"220 gsm cotton jersey","fit":"Relaxed fit","neckline":"Crew neck"}'),
    ('mens-clothing', 7, 'Striped Polo Shirt', 'A crisp cotton pique polo with woven tipping on the collar.', 34.00, '{"brand":"Atelier Dhaka","type":"polo shirt","material":"Cotton pique","fit":"Slim fit","pattern":"Striped"}'),
    ('mens-clothing', 8, 'Performance Polo', 'A quick-drying polo with four-way stretch for sport and travel.', 32.00, '{"brand":"Peakline","type":"polo shirt","material":"Recycled polyester","fit":"Athletic fit","pattern":"Solid"}'),
    ('mens-clothing', 9, 'Merino Crew Sweater', 'A fine-gauge merino blend sweater that works alone or over a shirt.', 69.00, '{"brand":"Nordwear","type":"sweater","material":"Merino wool blend","fit":"Regular fit","neckline":"Crew neck"}'),
    ('mens-clothing', 10, 'Cable Knit Sweater', 'A chunky lambswool blend knit with a raised cable pattern.', 64.00, '{"brand":"Riverside Supply","type":"sweater","material":"Lambswool blend","fit":"Classic fit","pattern":"Cable knit"}'),
    ('mens-clothing', 11, 'Zip-Up Hoodie', 'A brushed-back fleece hoodie with a full zip and zip side pockets.', 48.00, '{"brand":"Nordwear","type":"hoodie","material":"Cotton fleece","fit":"Regular fit","closure":"Full zip"}'),
    ('mens-clothing', 12, 'Graphic Pullover Hoodie', 'A relaxed pullover hoodie with a soft brushed interior and kangaroo pocket.', 45.00, '{"brand":"Peakline","type":"hoodie","material":"Cotton-poly fleece","fit":"Relaxed fit","closure":"Pullover"}'),
    ('mens-clothing', 13, 'Bomber Jacket', 'A lightweight bomber with ribbed trims and a water-repellent shell.', 95.00, '{"brand":"Riverside Supply","type":"jacket","material":"Nylon twill","fit":"Regular fit","closure":"Zip"}'),
    ('mens-clothing', 14, 'Quilted Puffer Jacket', 'A warm quilted jacket with recycled insulation for cool commutes.', 119.00, '{"brand":"Peakline","type":"jacket","material":"Recycled ripstop","fit":"Regular fit","closure":"Zip"}'),
    ('mens-clothing', 15, 'Denim Trucker Jacket', 'A timeless trucker jacket in sturdy 14 oz denim with copper buttons.', 89.00, '{"brand":"Riverside Supply","type":"jacket","material":"14 oz denim","fit":"Classic fit","closure":"Button"}'),
    ('mens-clothing', 16, 'Tailored Blazer', 'A sharp single-breasted blazer with a half-canvas chest piece.', 139.00, '{"brand":"Atelier Dhaka","type":"blazer","material":"Wool blend","fit":"Slim fit","lining":"Polyester"}'),
    ('mens-clothing', 17, 'Straight Fit Chinos', 'Everyday chinos in soft cotton twill with a clean straight leg.', 46.00, '{"brand":"Nordwear","type":"chinos","material":"Cotton twill","fit":"Straight fit","rise":"Mid rise"}'),
    ('mens-clothing', 18, 'Tapered Stretch Chinos', 'Comfort-stretch chinos that taper neatly toward the ankle.', 44.00, '{"brand":"Peakline","type":"chinos","material":"Cotton stretch twill","fit":"Tapered fit","rise":"Mid rise"}'),
    ('mens-clothing', 19, 'Slim Fit Jeans', 'Slim jeans with a touch of stretch for all-day comfort.', 54.00, '{"brand":"Riverside Supply","type":"jeans","material":"Stretch denim","fit":"Slim fit","rise":"Mid rise"}'),
    ('mens-clothing', 20, 'Relaxed Straight Jeans', 'Rugged rigid denim in a relaxed straight cut built to fade beautifully.', 52.00, '{"brand":"Riverside Supply","type":"jeans","material":"Rigid denim","fit":"Relaxed fit","rise":"Mid rise"}'),
    ('mens-clothing', 21, 'Cargo Jogger Pants', 'Cargo joggers with zipped pockets and ribbed cuffs for travel days.', 42.00, '{"brand":"Peakline","type":"joggers","material":"Cotton-poly blend","fit":"Tapered fit","pockets":"Cargo"}'),
    ('mens-clothing', 22, 'Cotton Drawstring Shorts', 'Weekend shorts with an elastic drawstring waist and side pockets.', 26.00, '{"brand":"Nordwear","type":"shorts","material":"Cotton twill","fit":"Regular fit","inseam":"7 inch"}'),
    ('mens-clothing', 23, 'Panjabi Kurta', 'A smart cotton-silk panjabi with a mandarin collar for festivals and Eid.', 58.00, '{"brand":"Meghna Threads","type":"panjabi","material":"Cotton silk blend","fit":"Regular fit","collar":"Mandarin"}'),
    ('mens-clothing', 24, 'Embroidered Eid Panjabi', 'A jacquard cotton panjabi finished with tonal chest embroidery.', 72.00, '{"brand":"Meghna Threads","type":"panjabi","material":"Jacquard cotton","fit":"Classic fit","collar":"Mandarin"}'),
    ('mens-clothing', 25, 'Cotton Kurta Set', 'A handloom cotton kurta with a matching pyjama for relaxed evenings.', 66.00, '{"brand":"Meghna Threads","type":"kurta set","material":"Handloom cotton","fit":"Regular fit","set_pieces":2}');

-- ─────────────────────────────────────────────
-- WOMEN'S CLOTHING — 25 models x 6 colours = 150 (Fatima Boutique)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('womens-clothing', 1, 'Floral Wrap Dress', 'A flattering wrap dress with a tie waist and a flowy midi skirt.', 68.00, '{"brand":"Velour & Vine","type":"dress","material":"Rayon crepe","fit":"Wrap fit","length":"Midi","pattern":"Floral"}'),
    ('womens-clothing', 2, 'Linen Midi Dress', 'A breezy linen-blend dress with side pockets and adjustable straps.', 74.00, '{"brand":"Velour & Vine","type":"dress","material":"Linen blend","fit":"A-line","length":"Midi","pattern":"Solid"}'),
    ('womens-clothing', 3, 'Pleated Maxi Dress', 'A floaty georgette maxi dress with fine pleats and a lined bodice.', 86.00, '{"brand":"Aster Row","type":"dress","material":"Georgette","fit":"Fit and flare","length":"Maxi","pattern":"Solid"}'),
    ('womens-clothing', 4, 'Cotton Sundress', 'A cheerful printed sundress with a smocked back and pockets.', 52.00, '{"brand":"Aster Row","type":"dress","material":"Printed cotton","fit":"A-line","length":"Midi","pattern":"Printed"}'),
    ('womens-clothing', 5, 'Silk Blend Kurti', 'A straight-cut kurti in a soft silk blend with delicate thread work.', 48.00, '{"brand":"Meghna Threads","type":"kurti","material":"Silk blend","fit":"Straight fit","length":"Knee length","pattern":"Solid"}'),
    ('womens-clothing', 6, 'Printed Cotton Kurti', 'An everyday cambric kurti with side slits and three-quarter sleeves.', 32.00, '{"brand":"Meghna Threads","type":"kurti","material":"Cambric cotton","fit":"Straight fit","length":"Knee length","pattern":"Printed"}'),
    ('womens-clothing', 7, 'A-Line Kurti', 'A relaxed rayon kurti that flares gently from the waist.', 29.00, '{"brand":"Meghna Threads","type":"kurti","material":"Rayon","fit":"A-line","length":"Calf length","pattern":"Solid"}'),
    ('womens-clothing', 8, 'Chikankari Cotton Kurta', 'A hand-embroidered cotton kurta with traditional chikankari detailing.', 64.00, '{"brand":"Meghna Threads","type":"kurta","material":"Hand-embroidered cotton","fit":"Relaxed fit","length":"Calf length","embroidery":"Chikankari"}'),
    ('womens-clothing', 9, 'Jamdani Saree', 'A handwoven jamdani saree with fine muslin texture and traditional motifs.', 145.00, '{"brand":"Jamdani House","type":"saree","material":"Handwoven cotton silk","fit":"Drape","length":"6.3 yards","weave":"Jamdani"}'),
    ('womens-clothing', 10, 'Cotton Handloom Saree', 'A breathable handloom cotton saree with a contrasting woven border.', 78.00, '{"brand":"Jamdani House","type":"saree","material":"Handloom cotton","fit":"Drape","length":"6.3 yards","weave":"Handloom"}'),
    ('womens-clothing', 11, 'Georgette Party Saree', 'A flowing georgette saree with subtle sequin work for evening events.', 112.00, '{"brand":"Jamdani House","type":"saree","material":"Georgette with sequin work","fit":"Drape","length":"6.3 yards","embellishment":"Sequin"}'),
    ('womens-clothing', 12, 'Salwar Kameez Set', 'A coordinated three-piece set with a cotton-silk tunic, trousers and dupatta.', 72.00, '{"brand":"Meghna Threads","type":"salwar kameez","material":"Cotton silk","fit":"Comfort fit","set_pieces":3,"pattern":"Solid"}'),
    ('womens-clothing', 13, 'Relaxed Linen Shirt', 'A breathable linen shirt with a curved hem that wears well tucked or loose.', 46.00, '{"brand":"Aster Row","type":"shirt","material":"European linen","fit":"Relaxed fit","collar":"Classic"}'),
    ('womens-clothing', 14, 'Satin Button-Down Blouse', 'A fluid satin blouse with covered buttons and a soft drape.', 39.00, '{"brand":"Velour & Vine","type":"blouse","material":"Satin polyester","fit":"Regular fit","sleeve":"Long sleeve"}'),
    ('womens-clothing', 15, 'Puff Sleeve Top', 'A crisp cotton poplin top with gathered puff sleeves and a square neck.', 34.00, '{"brand":"Velour & Vine","type":"top","material":"Cotton poplin","fit":"Regular fit","neckline":"Square"}'),
    ('womens-clothing', 16, 'Ribbed Knit Top', 'A stretchy ribbed top that layers neatly under jackets and cardigans.', 27.00, '{"brand":"Aster Row","type":"top","material":"Ribbed cotton","fit":"Slim fit","sleeve":"Short sleeve"}'),
    ('womens-clothing', 17, 'Cashmere Blend Cardigan', 'A cosy relaxed cardigan with deep pockets and natural shell buttons.', 98.00, '{"brand":"Velour & Vine","type":"cardigan","material":"Cashmere blend","fit":"Relaxed fit","closure":"Button"}'),
    ('womens-clothing', 18, 'Cropped Denim Jacket', 'A modern cropped denim jacket with a faded wash and raw hem.', 69.00, '{"brand":"Aster Row","type":"jacket","material":"Stretch denim","fit":"Slim fit","closure":"Button"}'),
    ('womens-clothing', 19, 'Tailored Work Blazer', 'A sharp single-breasted blazer in comfortable four-way stretch suiting.', 108.00, '{"brand":"Velour & Vine","type":"blazer","material":"Poly-viscose suiting","fit":"Tailored fit","lining":"Polyester"}'),
    ('womens-clothing', 20, 'High-Rise Skinny Jeans', 'High-rise skinny jeans with power stretch that keeps its shape.', 56.00, '{"brand":"Aster Row","type":"jeans","material":"Power-stretch denim","fit":"Skinny fit","rise":"High rise"}'),
    ('womens-clothing', 21, 'Wide-Leg Palazzo Pants', 'Flowy palazzo pants with a smocked waist for warm days.', 42.00, '{"brand":"Aster Row","type":"palazzo","material":"Crepe","fit":"Wide leg","rise":"High rise"}'),
    ('womens-clothing', 22, 'Pleated Midi Skirt', 'A sunray-pleated midi skirt with an elasticated waistband for easy styling.', 44.00, '{"brand":"Velour & Vine","type":"skirt","material":"Chiffon","fit":"A-line","length":"Midi"}'),
    ('womens-clothing', 23, 'Floral Lehenga Set', 'A festive lehenga set with intricate embroidery and a matching net dupatta.', 189.00, '{"brand":"Jamdani House","type":"lehenga","material":"Georgette with embroidery","fit":"Fit and flare","set_pieces":3,"occasion":"Festive"}'),
    ('womens-clothing', 24, 'Embroidered Dupatta', 'A lightweight organza dupatta with scalloped edges and thread embroidery.', 38.00, '{"brand":"Jamdani House","type":"dupatta","material":"Organza silk","fit":"Free size","dimensions":"2.25 x 1 metre"}'),
    ('womens-clothing', 25, 'Everyday Leggings', 'Ankle-length cotton-elastane leggings with a wide comfort waistband.', 16.00, '{"brand":"Aster Row","type":"leggings","material":"Cotton-elastane","fit":"Skinny fit","rise":"High rise"}');

-- ─────────────────────────────────────────────
-- FOOTWEAR — 14 models x 5 colours = 70 (Karim Fashion 40, Fatima Boutique 30)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('footwear', 1, 'Everyday Court Sneakers', 'Clean low-top sneakers in soft leather with a cushioned rubber cupsole.', 64.00, '{"brand":"Cedar & Co","model":"Court","type":"sneakers","material":"Full-grain leather","closure":"Lace-up","sole_material":"Rubber cupsole"}'),
    ('footwear', 2, 'Canvas Low-Top Trainers', 'Lightweight canvas trainers with a vulcanised sole for casual outfits.', 39.00, '{"brand":"Cedar & Co","model":"Canvas Low","type":"sneakers","material":"Canvas upper","closure":"Lace-up","sole_material":"Vulcanised rubber"}'),
    ('footwear', 3, 'Running Mesh Shoes', 'Breathable mesh runners with a springy EVA midsole for daily jogs.', 59.00, '{"brand":"Peakline","model":"Dash 2","type":"running shoes","material":"Engineered mesh","closure":"Lace-up","sole_material":"EVA foam"}'),
    ('footwear', 4, 'Trail Walking Shoes', 'Grippy walking shoes with a water-resistant suede upper for weekend trails.', 79.00, '{"brand":"Peakline","model":"Trail 4","type":"hiking shoes","material":"Water-resistant suede","closure":"Lace-up","sole_material":"Rubber lug"}'),
    ('footwear', 5, 'Classic Leather Loafers', 'Polished slip-on loafers with a flexible leather sole for smart-casual wear.', 72.00, '{"brand":"Brampton","model":"Classic Loafer","type":"loafers","material":"Polished leather","closure":"Slip-on","sole_material":"Leather sole"}'),
    ('footwear', 6, 'Suede Penny Loafers', 'Soft suede loafers with a saddle strap and a lightweight rubber sole.', 68.00, '{"brand":"Brampton","model":"Penny","type":"loafers","material":"Suede","closure":"Slip-on","sole_material":"Rubber sole"}'),
    ('footwear', 7, 'Oxford Dress Shoes', 'Formal Oxfords with closed lacing and a burnished calf leather finish.', 89.00, '{"brand":"Brampton","model":"Oxford 1","type":"formal shoes","material":"Calf leather","closure":"Lace-up","sole_material":"Leather sole"}'),
    ('footwear', 8, 'Chelsea Ankle Boots', 'Sleek suede Chelsea boots with elastic side panels and a pull tab.', 94.00, '{"brand":"Trailmark","model":"Chelsea","type":"boots","material":"Suede","closure":"Elastic side panels","sole_material":"Rubber sole"}'),
    ('footwear', 9, 'Lace-Up Combat Boots', 'Sturdy leather boots with a padded collar and deep-lug rubber outsole.', 104.00, '{"brand":"Trailmark","model":"Combat 9","type":"boots","material":"Full-grain leather","closure":"Lace-up","sole_material":"Rubber lug"}'),
    ('footwear', 10, 'Slide Sandals', 'One-piece moulded slides that are easy to rinse clean after the beach.', 19.00, '{"brand":"Breeze","model":"Slide","type":"slides","material":"EVA","closure":"Slip-on","sole_material":"EVA"}'),
    ('footwear', 11, 'Padded Comfort Sandals', 'Adjustable everyday sandals with a cushioned footbed for long walks.', 34.00, '{"brand":"Breeze","model":"Comfort 2","type":"sandals","material":"Synthetic leather","closure":"Velcro","sole_material":"Rubber"}'),
    ('footwear', 12, 'Espadrille Slip-Ons', 'Breathable canvas slip-ons with a braided jute midsole.', 36.00, '{"brand":"Aster Row","model":"Espadrille","type":"espadrilles","material":"Canvas and jute","closure":"Slip-on","sole_material":"Jute and rubber"}'),
    ('footwear', 13, 'Platform Sandals', 'Strappy platform sandals with an adjustable buckle and a lightweight sole.', 49.00, '{"brand":"Aster Row","model":"Platform","type":"platform sandals","material":"Faux leather","closure":"Buckle","sole_material":"Rubber"}'),
    ('footwear', 14, 'Suede Clogs', 'Easy slip-on clogs with a contoured footbed and a low block heel.', 54.00, '{"brand":"Aster Row","model":"Clog","type":"clogs","material":"Suede","closure":"Slip-on","sole_material":"Wood-look rubber"}');

-- ─────────────────────────────────────────────
-- ACCESSORIES — 14 models x 5 colours = 70 (Karim Fashion 40, Fatima Boutique 30)
-- ─────────────────────────────────────────────
INSERT INTO seed_models VALUES
    ('accessories', 1, 'Heritage Leather Watch', 'A classic three-hand watch with a stitched leather strap and mineral glass.', 55.00, '{"brand":"Brampton","model":"Heritage 42","type":"watch","material":"Full-grain leather","strap_material":"Leather","case_material":"Stainless steel","case_diameter_mm":42,"water_resistance_m":50,"movement":"Quartz","weight_g":68}'),
    ('accessories', 2, 'Minimalist Mesh Watch', 'A slim minimal dial on a flexible Milanese steel mesh band.', 62.00, '{"brand":"Brampton","model":"Milan 40","type":"watch","material":"Milanese steel mesh","strap_material":"Stainless steel mesh","case_material":"Stainless steel","case_diameter_mm":40,"water_resistance_m":30,"movement":"Quartz","weight_g":72}'),
    ('accessories', 3, 'Automatic Field Watch', 'A rugged automatic field watch with luminous hands and a canvas strap.', 129.00, '{"brand":"Brampton","model":"Field Auto","type":"watch","material":"Canvas","strap_material":"Canvas","case_material":"Stainless steel","case_diameter_mm":39,"water_resistance_m":100,"movement":"Automatic","weight_g":74}'),
    ('accessories', 4, 'Metro Laptop Backpack', 'A structured commute backpack with a padded 15-inch laptop sleeve.', 64.00, '{"brand":"Trailmark","model":"Metro 24","type":"backpack","material":"Water-resistant polyester","capacity_litres":24,"dimensions":"48 x 32 x 16 cm","weight_kg":0.85,"laptop_sleeve":true}'),
    ('accessories', 5, 'Canvas Daypack', 'A compact waxed-canvas daypack with a drawstring top and front pocket.', 49.00, '{"brand":"Trailmark","model":"Canvas 15","type":"backpack","material":"Waxed canvas","capacity_litres":15,"dimensions":"40 x 28 x 12 cm","weight_kg":0.6,"laptop_sleeve":false}'),
    ('accessories', 6, 'Hiking Rucksack 35L', 'A ventilated trekking rucksack with a rain cover and hip belt pockets.', 89.00, '{"brand":"Trailmark","model":"Ridge 35","type":"backpack","material":"Ripstop nylon","capacity_litres":35,"dimensions":"62 x 32 x 24 cm","weight_kg":1.15,"laptop_sleeve":false}'),
    ('accessories', 7, 'Aviator Polarized Sunglasses', 'Metal-frame aviators with glare-cutting polarized lenses and a hard case.', 48.00, '{"brand":"Solace","model":"Aviator","type":"sunglasses","material":"Metal frame","frame_material":"Metal","lens_color":"Smoke Grey","uv_protection":"UV400","polarized":true}'),
    ('accessories', 8, 'Round Retro Sunglasses', 'Round acetate frames with warm brown lenses for a vintage look.', 35.00, '{"brand":"Solace","model":"Round","type":"sunglasses","material":"Acetate frame","frame_material":"Acetate","lens_color":"Brown","uv_protection":"UV400","polarized":false}'),
    ('accessories', 9, 'Wayfarer Classic Sunglasses', 'A timeless wayfarer silhouette with dark green UV400 lenses.', 42.00, '{"brand":"Solace","model":"Wayfarer","type":"sunglasses","material":"Acetate frame","frame_material":"Acetate","lens_color":"Dark Green","uv_protection":"UV400","polarized":false}'),
    ('accessories', 10, 'Bifold Leather Wallet', 'A slim bifold wallet with eight card slots and RFID-blocking lining.', 29.00, '{"brand":"Brampton","model":"Bifold 8","type":"wallet","material":"Full-grain leather","card_slots":8,"dimensions":"11 x 9 x 1.5 cm","rfid_blocking":true,"weight_g":85}'),
    ('accessories', 11, 'Reversible Leather Belt', 'A two-sided leather belt with a brushed brass buckle for work or weekends.', 27.00, '{"brand":"Brampton","model":"Reversible 35","type":"belt","material":"Leather","width_mm":35,"buckle_material":"Brass","reversible":true}'),
    ('accessories', 12, 'Six-Panel Baseball Cap', 'A soft brushed-cotton cap with an adjustable metal buckle strap.', 19.00, '{"brand":"Aster Row","model":"Classic 6","type":"cap","material":"Brushed cotton twill","adjustable":true,"closure":"Buckle strap"}'),
    ('accessories', 13, 'Linen Tote Bag', 'A roomy linen-canvas tote with an interior pocket for market days.', 34.00, '{"brand":"Velour & Vine","model":"Market Tote","type":"tote bag","material":"Linen canvas","capacity_litres":14,"dimensions":"38 x 36 x 10 cm","weight_kg":0.4}'),
    ('accessories', 14, 'Printed Silk Scarf', 'A lightweight mulberry silk scarf with hand-rolled edges and a floral print.', 44.00, '{"brand":"Velour & Vine","model":"Silk 90","type":"scarf","material":"Mulberry silk","dimensions":"90 x 90 cm","weight_g":65}');

-- MODELS_END

-- Generate one row per slot. idx orders products within a category; model and
-- colour indices are derived from it, so every combination is used exactly once.
WITH generated AS (
    SELECT gs.n, s.category_slug, s.vendor_slug,
           CAST(ROW_NUMBER() OVER (PARTITION BY s.category_slug ORDER BY gs.n) AS integer) AS idx
    FROM seed_product_slots s
    CROSS JOIN LATERAL generate_series(s.n_start, s.n_end) AS gs(n)
),
model_counts AS (
    SELECT category_slug, COUNT(*)::int AS model_count
    FROM seed_models
    GROUP BY category_slug
),
picked AS (
    SELECT g.n, g.idx, g.category_slug, g.vendor_slug,
           ((g.idx - 1) % mc.model_count) + 1 AS model_no,
           (((g.idx - 1) / mc.model_count) + 1) AS color_no
    FROM generated g
    JOIN model_counts mc USING (category_slug)
),
assembled AS (
    SELECT p.n, p.idx, p.category_slug, p.vendor_slug, p.model_no,
           m.base_name, m.blurb, m.price, m.specs,
           col.color,
           CASE
               WHEN p.category_slug = 'mens-clothing'
                   THEN (ARRAY['S','M','L','XL','XXL'])[1 + ((p.idx * 3 + p.model_no) % 5)]
               WHEN p.category_slug = 'womens-clothing'
                   THEN (ARRAY['XS','S','M','L','XL'])[1 + ((p.idx * 3 + p.model_no) % 5)]
               WHEN p.category_slug = 'footwear'
                   THEN (35 + ((p.idx * 7 + p.model_no * 3) % 11))::text
           END AS size_value,
           (('x' || substr(md5('product-status:' || p.n), 1, 7))::bit(28)::int) % 100 AS status_roll,
           (('x' || substr(md5('product-stock:' || p.n), 1, 7))::bit(28)::int) % 120 AS stock_roll
    FROM picked p
    JOIN seed_models m ON m.category_slug = p.category_slug AND m.model_no = p.model_no
    JOIN seed_colors col ON col.category_slug = p.category_slug AND col.color_no = p.color_no
),
finished AS (
    SELECT a.*,
           a.base_name || ' - ' || a.color ||
               CASE WHEN a.size_value IS NOT NULL THEN ' / ' || a.size_value ELSE '' END AS product_name,
           a.specs || jsonb_build_object('color', a.color) ||
               CASE WHEN a.size_value IS NOT NULL THEN jsonb_build_object('size', a.size_value) ELSE '{}'::jsonb END AS product_attributes
    FROM assembled a
)
INSERT INTO products (vendor_id, category_id, sku, name, slug, description, price, stock_quantity, status, attributes)
SELECT v.id, c.id,
       'SKU-' || lpad(f.n::text, 5, '0'),
       f.product_name,
       'product-' || f.n,
       f.blurb || ' Available in ' || f.color || '.',
       f.price,
       CASE WHEN f.status_roll BETWEEN 5 AND 9 THEN 0 ELSE 8 + f.stock_roll END,
       CASE WHEN f.status_roll < 5 THEN 'inactive'
            WHEN f.status_roll < 10 THEN 'out_of_stock'
            ELSE 'active' END,
       f.product_attributes
FROM finished f
JOIN vendors v ON v.store_slug = f.vendor_slug
JOIN categories c ON c.slug = f.category_slug
ORDER BY f.n;

DROP TABLE seed_models;
DROP TABLE seed_colors;
DROP TABLE seed_product_slots;
