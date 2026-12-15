-- How fresh Nordic Home's data is: the newest ocean event in BigQuery, and how
-- many minutes ago it arrived. Target: under 60. The alerts fire at 45.
SELECT
  MAX(publish_time) AS newest_event_arrived,
  TIMESTAMP_DIFF(CURRENT_TIMESTAMP(), MAX(publish_time), MINUTE) AS minutes_behind,
  COUNT(*) AS events_last_hour
FROM `${dataset}.ocean_events_raw`
WHERE publish_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
