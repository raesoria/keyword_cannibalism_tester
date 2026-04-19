-- ==========================================
-- PetsRPals Keyword Cannibalization Scan
-- Sample SQL for product-page overlap detection
-- ==========================================
--
-- Current Search Table:
-- search_console_pages (
--   event_date DATE,
--   query VARCHAR(255),
--   landing_page TEXT,
--   clicks INT,
--   impressions INT,
--   ctr DECIMAL(8,4),
--   avg_position DECIMAL(8,2)
-- )
--
-- Goal:
-- Detect cases where multiple PetsRPals product URLs compete for the same
-- branded or high-intent candle / oil queries.

WITH normalized AS (
    SELECT
        LOWER(TRIM(query)) AS query,
        LOWER(TRIM(landing_page)) AS landing_page,
        SUM(clicks) AS total_clicks,
        SUM(impressions) AS total_impressions,
        ROUND(SUM(clicks) * 1.0 / NULLIF(SUM(impressions), 0), 4) AS calc_ctr,
        ROUND(AVG(avg_position), 2) AS avg_position
    FROM search_console_pages
    WHERE event_date >= CURRENT_DATE - INTERVAL '90 days'
      AND landing_page LIKE 'https://soriabio.com'
      AND query IS NOT NULL
      AND TRIM(query) <> ''
      AND (
            query ILIKE '%dmca%'
         OR query ILIKE '%takedown%'
         OR query ILIKE '%stolen content%'
         OR query ILIKE '%dmca takedown%'
         OR query ILIKE '%deepfakes%'
         OR query ILIKE '%deep fakes%'
         
      )
    GROUP BY
        LOWER(TRIM(query)),
        LOWER(TRIM(landing_page))
),

competing_queries AS (
    SELECT
        query,
        COUNT(DISTINCT landing_page) AS ranking_url_count,
        SUM(total_clicks) AS query_clicks,
        SUM(total_impressions) AS query_impressions
    FROM normalized
    GROUP BY query
    HAVING COUNT(DISTINCT landing_page) > 1
),

ranked_pages AS (
    SELECT
        n.query,
        n.landing_page,
        n.total_clicks,
        n.total_impressions,
        n.calc_ctr,
        n.avg_position,
        ROW_NUMBER() OVER (
            PARTITION BY n.query
            ORDER BY
                n.total_clicks DESC,
                n.total_impressions DESC,
                n.avg_position ASC,
                n.landing_page
        ) AS page_rank
    FROM normalized n
    INNER JOIN competing_queries cq
        ON n.query = cq.query
),

cannibalization_report AS (
    SELECT
        rp.query,
        COUNT(*) AS total_urls_ranking,

        MAX(CASE WHEN rp.page_rank = 1 THEN rp.landing_page END) AS primary_url,
        MAX(CASE WHEN rp.page_rank = 1 THEN rp.total_clicks END) AS primary_clicks,
        MAX(CASE WHEN rp.page_rank = 1 THEN rp.total_impressions END) AS primary_impressions,
        MAX(CASE WHEN rp.page_rank = 1 THEN rp.calc_ctr END) AS primary_ctr,
        MAX(CASE WHEN rp.page_rank = 1 THEN rp.avg_position END) AS primary_position,

        MAX(CASE WHEN rp.page_rank = 2 THEN rp.landing_page END) AS competing_url_1,
        MAX(CASE WHEN rp.page_rank = 2 THEN rp.total_clicks END) AS competing_clicks_1,
        MAX(CASE WHEN rp.page_rank = 2 THEN rp.total_impressions END) AS competing_impressions_1,
        MAX(CASE WHEN rp.page_rank = 2 THEN rp.calc_ctr END) AS competing_ctr_1,
        MAX(CASE WHEN rp.page_rank = 2 THEN rp.avg_position END) AS competing_position_1,

        MAX(CASE WHEN rp.page_rank = 3 THEN rp.landing_page END) AS competing_url_2,
        MAX(CASE WHEN rp.page_rank = 3 THEN rp.total_clicks END) AS competing_clicks_2,
        MAX(CASE WHEN rp.page_rank = 3 THEN rp.total_impressions END) AS competing_impressions_2,
        MAX(CASE WHEN rp.page_rank = 3 THEN rp.calc_ctr END) AS competing_ctr_2,
        MAX(CASE WHEN rp.page_rank = 3 THEN rp.avg_position END) AS competing_position_2
    FROM ranked_pages rp
    GROUP BY rp.query
)

SELECT
    query,
    total_urls_ranking,
    primary_url,
    primary_clicks,
    primary_impressions,
    primary_ctr,
    primary_position,
    competing_url_1,
    competing_clicks_1,
    competing_impressions_1,
    competing_ctr_1,
    competing_position_1,
    competing_url_2,
    competing_clicks_2,
    competing_impressions_2,
    competing_ctr_2,
    competing_position_2,
    CASE
        WHEN total_urls_ranking >= 3 THEN 'High cannibalization risk'
        WHEN total_urls_ranking = 2 THEN 'Moderate cannibalization risk'
        ELSE 'Review manually'
    END AS cannibalization_flag
FROM cannibalization_report
ORDER BY total_urls_ranking DESC, primary_clicks DESC, query;

-- Optional next step:
-- Compare flagged queries against the canonical target URL in your product feed
-- so only the strongest product page remains index-preferred for each query cluster.
