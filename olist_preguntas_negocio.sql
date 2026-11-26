/* =====================================================================
   Olist E-commerce: Delivery Performance & Customer Satisfaction
   Database: PostgreSQL | Schema: public
   Author: Jorge Antonio Cassal Valencia

   Tables:
     olist_orders_dataset, olist_order_items_dataset,
     olist_products_dataset, olist_sellers_dataset,
     olist_order_reviews_dataset, product_category_name_translation

   Definition of "late": the order was delivered to the customer after
   the estimated delivery date (date-level comparison).
   Scope: orders with status 'delivered' and a recorded delivery date.

   Date columns are cast explicitly (::date / ::timestamp) because the
   source CSV files store them as text.
   ===================================================================== */


-- Environment check: active database and available tables
SELECT current_database(), current_schema();

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY table_name;


/* ---------------------------------------------------------------------
   Q1. What share of orders arrive late?
   --------------------------------------------------------------------- */

-- Q1a. Overall late-delivery rate
SELECT
    COUNT(*) AS delivered_orders,
    SUM(CASE WHEN order_delivered_customer_date::date
                > order_estimated_delivery_date::date THEN 1 ELSE 0 END) AS late_orders,
    ROUND(100.0 * SUM(CASE WHEN order_delivered_customer_date::date
                            > order_estimated_delivery_date::date THEN 1 ELSE 0 END)
          / COUNT(*), 2) AS pct_late
FROM olist_orders_dataset
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL;

-- Q1b. Monthly trend (months with fewer than 100 orders excluded)
SELECT
    TO_CHAR(order_purchase_timestamp::timestamp, 'YYYY-MM') AS purchase_month,
    COUNT(*) AS delivered_orders,
    ROUND(100.0 * SUM(CASE WHEN order_delivered_customer_date::date
                            > order_estimated_delivery_date::date THEN 1 ELSE 0 END)
          / COUNT(*), 2) AS pct_late
FROM olist_orders_dataset
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
GROUP BY purchase_month
HAVING COUNT(*) >= 100
ORDER BY purchase_month;


/* ---------------------------------------------------------------------
   Q2. Which sellers have the worst logistics performance?
   Two metrics:
     - pct_late_to_customer: delivered after the estimated date
     - pct_late_handover:    handed to the carrier after the seller's
                             shipping limit date (seller-driven delay)
   Sellers with at least 30 delivered orders.
   --------------------------------------------------------------------- */
WITH seller_orders AS (
    SELECT
        oi.seller_id,
        o.order_id,
        o.order_purchase_timestamp::date          AS purchase_date,
        o.order_delivered_customer_date::date     AS delivered_date,
        o.order_estimated_delivery_date::date     AS estimated_date,
        o.order_delivered_carrier_date::timestamp AS carrier_handover,
        MAX(oi.shipping_limit_date::timestamp)    AS shipping_limit
    FROM olist_order_items_dataset oi
    JOIN olist_orders_dataset o ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY oi.seller_id, o.order_id, o.order_purchase_timestamp,
             o.order_delivered_customer_date, o.order_estimated_delivery_date,
             o.order_delivered_carrier_date
)
SELECT
    so.seller_id,
    s.seller_state,
    COUNT(*) AS orders,
    ROUND(AVG(so.delivered_date - so.purchase_date), 1)  AS avg_delivery_days,
    ROUND(AVG(so.delivered_date - so.estimated_date), 1) AS avg_days_vs_estimate,  -- positive = late
    ROUND(100.0 * AVG(CASE WHEN so.delivered_date > so.estimated_date
                           THEN 1 ELSE 0 END), 2) AS pct_late_to_customer,
    ROUND(100.0 * AVG(CASE WHEN so.carrier_handover > so.shipping_limit
                           THEN 1 ELSE 0 END), 2) AS pct_late_handover
FROM seller_orders so
JOIN olist_sellers_dataset s ON s.seller_id = so.seller_id
GROUP BY so.seller_id, s.seller_state
HAVING COUNT(*) >= 30
ORDER BY pct_late_to_customer DESC
LIMIT 20;


/* ---------------------------------------------------------------------
   Q3. Which product categories have the most delivery problems?
   Each order is counted once per category.
   Categories with at least 100 orders.
   --------------------------------------------------------------------- */
WITH delivered_orders AS (
    SELECT
        order_id,
        order_delivered_customer_date::date - order_purchase_timestamp::date      AS delivery_days,
        order_delivered_customer_date::date - order_estimated_delivery_date::date AS days_vs_estimate,
        CASE WHEN order_delivered_customer_date::date
                > order_estimated_delivery_date::date THEN 1 ELSE 0 END AS is_late
    FROM olist_orders_dataset
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
),
order_category AS (
    SELECT DISTINCT
        d.order_id,
        COALESCE(ct.product_category_name_english,
                 p.product_category_name, 'unknown') AS category,
        d.delivery_days,
        d.days_vs_estimate,
        d.is_late
    FROM delivered_orders d
    JOIN olist_order_items_dataset oi ON oi.order_id = d.order_id
    JOIN olist_products_dataset p     ON p.product_id = oi.product_id
    LEFT JOIN product_category_name_translation ct
           ON ct.product_category_name = p.product_category_name
)
SELECT
    category,
    COUNT(*) AS orders,
    ROUND(AVG(delivery_days), 1)    AS avg_delivery_days,
    ROUND(AVG(days_vs_estimate), 1) AS avg_days_vs_estimate,
    ROUND(100.0 * AVG(is_late), 2)  AS pct_late
FROM order_category
GROUP BY category
HAVING COUNT(*) >= 100
ORDER BY pct_late DESC
LIMIT 15;


/* ---------------------------------------------------------------------
   Q4. How do delivery delays affect customer satisfaction?
   Delay is grouped into buckets and compared against the average
   review score and the share of negative (1–2 star) reviews.
   --------------------------------------------------------------------- */
WITH order_review AS (
    -- some orders have more than one review: averaged per order
    SELECT order_id, AVG(review_score) AS score
    FROM olist_order_reviews_dataset
    GROUP BY order_id
),
order_delay AS (
    SELECT
        o.order_id,
        o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date AS delay_days,
        r.score
    FROM olist_orders_dataset o
    JOIN order_review r ON r.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT
    CASE
        WHEN delay_days <= 0  THEN '0. On time or early'
        WHEN delay_days <= 3  THEN '1. 1-3 days late'
        WHEN delay_days <= 7  THEN '2. 4-7 days late'
        WHEN delay_days <= 14 THEN '3. 8-14 days late'
        ELSE                       '4. 15+ days late'
    END AS delay_bucket,
    COUNT(*) AS orders,
    ROUND(AVG(score), 2) AS avg_review_score,
    ROUND(100.0 * AVG(CASE WHEN score <= 2 THEN 1 ELSE 0 END), 2) AS pct_negative_reviews,
    ROUND(100.0 * AVG(CASE WHEN score = 5  THEN 1 ELSE 0 END), 2) AS pct_5_star
FROM order_delay
GROUP BY delay_bucket
ORDER BY delay_bucket;


/* ---------------------------------------------------------------------
   Q5. Which sellers are best and worst positioned?
   Composite score (0–1) combining three metrics, each converted to a
   percentile so they are comparable:
     - revenue           (higher is better)
     - avg review score  (higher is better)
     - % late deliveries (lower is better)
   Sellers with at least 30 delivered orders.
   --------------------------------------------------------------------- */
WITH order_review AS (
    SELECT order_id, AVG(review_score) AS score
    FROM olist_order_reviews_dataset
    GROUP BY order_id
),
seller_sales AS (
    SELECT seller_id,
           COUNT(DISTINCT order_id) AS orders,
           SUM(price)               AS revenue
    FROM olist_order_items_dataset
    GROUP BY seller_id
),
seller_orders AS (
    SELECT DISTINCT
        oi.seller_id,
        o.order_id,
        CASE WHEN o.order_delivered_customer_date::date
                > o.order_estimated_delivery_date::date THEN 1 ELSE 0 END AS is_late,
        r.score
    FROM olist_order_items_dataset oi
    JOIN olist_orders_dataset o ON o.order_id = oi.order_id
    LEFT JOIN order_review r ON r.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
metrics AS (
    SELECT
        so.seller_id,
        ss.orders,
        ROUND(ss.revenue::numeric, 2)     AS revenue,
        ROUND(AVG(so.score)::numeric, 2)  AS avg_review_score,
        ROUND(100.0 * AVG(so.is_late), 2) AS pct_late
    FROM seller_orders so
    JOIN seller_sales ss ON ss.seller_id = so.seller_id
    GROUP BY so.seller_id, ss.orders, ss.revenue
    HAVING COUNT(*) >= 30
),
scored AS (
    SELECT
        m.*,
        ROUND((
              PERCENT_RANK() OVER (ORDER BY revenue)
            + PERCENT_RANK() OVER (ORDER BY avg_review_score)
            + PERCENT_RANK() OVER (ORDER BY pct_late DESC)   -- fewer late orders = better
        )::numeric / 3, 3) AS composite_score
    FROM metrics m
)
SELECT
    RANK() OVER (ORDER BY composite_score DESC) AS seller_rank,
    seller_id,
    orders,
    revenue,
    avg_review_score,
    pct_late,
    composite_score,
    CASE NTILE(4) OVER (ORDER BY composite_score DESC)
        WHEN 1 THEN 'Top 25%'
        WHEN 2 THEN 'Upper-mid'
        WHEN 3 THEN 'Lower-mid'
        ELSE        'Bottom 25%'
    END AS segment
FROM scored
ORDER BY seller_rank;
