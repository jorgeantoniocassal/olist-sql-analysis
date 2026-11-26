# Olist E-commerce: Delivery Performance & Customer Satisfaction (SQL)

SQL analysis of ~100K orders from **Olist**, a Brazilian e-commerce marketplace, to answer five business questions about late deliveries, seller logistics, product categories and their impact on customer reviews.

**Tools:** PostgreSQL · DBeaver · SQL (CASE, GROUP BY, JOINs, CTEs, window functions)
**Dataset:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle, 2016–2018)
**Code:** [`olist_preguntas_negocio.sql`](olist_preguntas_negocio.sql)

---

## Key findings

- **6.8%** of delivered orders arrive late, but the rate spiked to **19%** in March 2018.
- **Even 1–3 days of delay** drops the average review from **4.29 to 3.29 stars** and triples negative reviews.
- **Seller matters more than category:** the worst sellers reach 17–33% late deliveries, while categories range only 7–12%.
- The **top 25% of sellers generate 40% of revenue** with 4× fewer late deliveries than the bottom 25%.

---

## Data model

| Table | Rows | Used for |
|---|---|---|
| `olist_orders_dataset` | 99,441 | Order status and purchase / delivery / estimated dates |
| `olist_order_items_dataset` | 112,650 | Seller, product, price, shipping limit date |
| `olist_order_reviews_dataset` | 99,224 | Review score (1–5) |
| `olist_products_dataset` | 32,951 | Product category |
| `olist_sellers_dataset` | 3,095 | Seller location |
| `product_category_name_translation` | 71 | Category names in English |

**Definition of "late":** an order whose delivery date to the customer is after the estimated delivery date. Only orders with status `delivered` and a recorded delivery date are included (96,470 orders).

---

## 1. What share of orders arrive late?
*SQL: `CASE`, `GROUP BY`*

| Delivered orders | Late orders | % late |
|---|---|---|
| 96,470 | 6,534 | **6.77%** |

Late deliveries are not evenly spread over time. A typical month stays around **3–4%**, but the rate jumped to **12.4% in November 2017** (Black Friday, +63% order volume) and peaked at **19.0% in March 2018**, nearly 1 in 5 orders. Performance recovered quickly, reaching **1.2% in June 2018**.

*Months with fewer than 100 orders (late 2016) were excluded to avoid misleading percentages.*

## 2. Which sellers have the worst logistics performance?
*SQL: `JOIN`, `AVG`, CTE*

The 20 worst sellers (≥30 orders) have late-delivery rates of **17–33%**, 3–5× the platform average.

Comparing late deliveries with **late handovers to the carrier** shows two different profiles:

| Profile | Example | % late to customer | % late handover to carrier | Likely cause |
|---|---|---|---|---|
| Seller-driven | `835f0f…` | 26.2% | **73.8%** | Seller dispatches late |
| Carrier / route-driven | `ef990a…` | 20.9% | **0%** | Seller ships on time, but the delivery is still late |

Each profile needs a different action: seller accountability vs. carrier and route review. The highest-volume offender (389 orders, 19% late) generates more late orders than any other seller, which shows that the late *rate* alone understates impact.

## 3. Which product categories have the most delivery problems?
*SQL: `JOIN`, CTEs*

| Category | Orders | % late | ≈ Late orders |
|---|---|---|---|
| audio | 348 | 11.78% | 41 |
| bed_bath_table | 9,272 | 7.43% | 689 |
| health_beauty | 8,647 | 7.51% | 649 |
| watches_gifts | 5,493 | 7.39% | 406 |

Category has a **much weaker effect than seller**: most categories fall between 7.3% and 9.4%. In absolute terms, high-volume categories matter most. Office furniture has the longest delivery time (20.6 days) but only an 8% late rate, showing that longer estimates set accurate customer expectations.

## 4. How do delays affect customer satisfaction?
*SQL: `JOIN`, aggregations, `CASE` buckets*

| Delay | Orders | Avg. rating | % negative reviews (1–2★) | % 5★ |
|---|---|---|---|---|
| On time or early | 89,443 | **4.29** | 9.2% | 62.2% |
| 1–3 days late | 1,852 | 3.29 | 32.2% | 33.2% |
| 4–7 days late | 1,748 | 2.11 | 67.6% | 14.1% |
| 8–14 days late | 1,446 | 1.67 | 80.1% | 6.9% |
| 15+ days late | 1,335 | 1.73 | 78.2% | 7.2% |

Delays show a strong, immediate association with lower ratings. **Just 1–3 days late cuts the average by a full star and triples negative reviews.** After one week, satisfaction bottoms out at ~1.7 stars with ~80% negative reviews, so the first few days of delay are where intervention matters most.

## 5. Which sellers are best and worst positioned?
*SQL: CTEs, window functions (`PERCENT_RANK`, `RANK`, `NTILE`)*

I built a composite score (0–1) that combines **revenue**, **average rating** and **late-delivery rate**, each converted to a percentile, and ranked the 627 sellers with ≥30 orders.

| Segment | Sellers | Share of revenue | Avg. rating | Avg. % late |
|---|---|---|---|---|
| Top 25% | 157 | **40.1%** | 4.40 | **3.0%** |
| Upper-mid | 157 | 27.0% | 4.26 | 4.4% |
| Lower-mid | 157 | 23.0% | 4.10 | 7.1% |
| Bottom 25% | 156 | **9.9%** | 3.87 | **11.6%** |

The sellers flagged in Question 2 for poor logistics land at the very bottom of the ranking, which supports the results. The clearest opportunity is the **highest-revenue seller (R$229K)**, which ranks mid-table only because of a 10.5% late rate.

*Limitation: the three metrics are equally weighted; weights could be adjusted to business priorities.*

---

## Recommendations

1. **Prioritize avoiding the first days of delay.** That is where most satisfaction is lost.
2. **Separate seller-driven from carrier-driven delays** and apply different actions to each.
3. **Focus on high-volume sellers and categories.** Small improvements there prevent the most late orders.
4. **Plan capacity for demand peaks** (e.g., Black Friday) and investigate the Feb–Mar 2018 spike.

---

## How to reproduce

1. Download the dataset from Kaggle and create a PostgreSQL database.
2. Import the CSV files (table names = file names, without `.csv`).
3. Run each query in [`olist_preguntas_negocio.sql`](olist_preguntas_negocio.sql).

---

**Jorge Antonio Cassal Valencia**, Chemical Engineer & Data Analyst
[LinkedIn](https://www.linkedin.com/in/jorge-antonio-cassal-valencia-093194335) · [Portfolio](https://web-page-a7d9a3.netlify.app/) · Valencia.cassval@gmail.com
