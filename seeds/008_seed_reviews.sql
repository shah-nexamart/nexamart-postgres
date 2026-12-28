-- 008_seed_reviews.sql
-- 220 verified reviews drawn deterministically from delivered order items of
-- active products. Each (product_id, user_id) pair is unique because reviews
-- have a UNIQUE(product_id, user_id) constraint and the service only accepts a
-- review after a delivered purchase. Ratings skew positive with varied comments.

WITH delivered_items AS MATERIALIZED (
    SELECT oi.id AS order_item_id, oi.product_id, o.user_id, o.created_at AS order_created_at
    FROM order_items oi
    JOIN orders o ON o.id = oi.order_id
    JOIN products p ON p.id = oi.product_id
    WHERE o.status = 'delivered'
      AND o.order_number LIKE 'NXM-2026-%'
      AND p.status = 'active'
      AND p.deleted_at IS NULL
),
unique_pairs AS (
    SELECT DISTINCT ON (di.product_id, di.user_id)
           di.order_item_id, di.product_id, di.user_id, di.order_created_at
    FROM delivered_items di
    ORDER BY di.product_id, di.user_id, md5('review:' || di.order_item_id)
),
selected AS MATERIALIZED (
    SELECT up.*,
           (('x' || substr(md5('review-rating:' || up.order_item_id), 1, 7))::bit(28)::int) % 100 AS r_rating,
           (('x' || substr(md5('review-comment:' || up.order_item_id), 1, 7))::bit(28)::int) AS r_comment,
           (('x' || substr(md5('review-time:' || up.order_item_id), 1, 7))::bit(28)::int) AS r_time
    FROM unique_pairs up
    ORDER BY md5('review-pick:' || up.product_id || ':' || up.user_id)
    LIMIT 220
),
rated AS (
    SELECT s.*,
           CASE
               WHEN s.r_rating < 46 THEN 5
               WHEN s.r_rating < 76 THEN 4
               WHEN s.r_rating < 88 THEN 3
               WHEN s.r_rating < 95 THEN 2
               ELSE 1
           END AS rating
    FROM selected s
),
commented AS (
    SELECT r.*,
           CASE r.rating
               WHEN 5 THEN (ARRAY[
                   'Exactly as described and the quality feels better than I expected.',
                   'Excellent product, arrived earlier than the estimated delivery date.',
                   'Great value for money. I have already recommended it to friends.',
                   'Packaging was neat and the item looks even better in person.',
                   'Works perfectly and feels well made. Very happy with this purchase.',
                   'Second time ordering from this store and still impressed.',
                   'Bought it as a gift and the recipient loved it.',
                   'Fantastic quality, smooth delivery and no issues at all.',
                   'Looks premium, works just as advertised and was easy to set up.',
                   'Really pleased with this order. Would happily buy again.'
               ])[1 + (r.r_comment % 10)]
               WHEN 4 THEN (ARRAY[
                   'Really good product with minor room for improvement.',
                   'Very happy with the purchase overall.',
                   'Good quality for the price and delivery was on time.',
                   'Works well, though the packaging could be a little sturdier.',
                   'Nearly perfect, just slightly different from the photos.',
                   'Solid build and comfortable to use every day.',
                   'Would recommend to anyone looking for good value.',
                   'Arrived on time and matches the description well.'
               ])[1 + (r.r_comment % 8)]
               WHEN 3 THEN (ARRAY[
                   'Decent product. It does the job but nothing special.',
                   'Average quality for the price, though no major complaints.',
                   'Okay overall, delivery took a little longer than expected.',
                   'Mixed feelings, but it works as intended.',
                   'Fine for occasional use, not sure about long-term durability.',
                   'Looks good but a few details feel cheaper than expected.',
                   'Reasonable value if you catch it on a sale.'
               ])[1 + (r.r_comment % 7)]
               WHEN 2 THEN (ARRAY[
                   'A bit disappointed with the finish quality.',
                   'Not quite what I expected from the description.',
                   'Works, but feels flimsy for the price.',
                   'Delivery was late and the outer box arrived dented.',
                   'The colour looks different from the listing photos.',
                   'Had an issue at first, though customer support responded.'
               ])[1 + (r.r_comment % 6)]
               ELSE (ARRAY[
                   'Arrived damaged and the packaging was poor.',
                   'Did not match the description at all.',
                   'Stopped working after a few days of use.',
                   'Very disappointing quality for the price.',
                   'Wrong variant arrived and the return process was slow.'
               ])[1 + (r.r_comment % 5)]
           END AS comment
    FROM rated r
)
INSERT INTO reviews (product_id, user_id, rating, comment, verified_purchase, created_at, updated_at)
SELECT product_id, user_id, rating, comment, TRUE,
       order_created_at + make_interval(days => 6 + (r_time % 10), hours => r_time % 12),
       order_created_at + make_interval(days => 6 + (r_time % 10), hours => r_time % 12)
FROM commented;
