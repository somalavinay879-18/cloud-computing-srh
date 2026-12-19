-- One row per ocean event. Duplicates (the same event_id sent twice) are
-- removed, keeping the first one Pub/Sub delivered. The partner feed's field
-- names (carrier_code, occurred_at) are mapped to ours, so its events land
-- under the right carrier instead of NULL. The generator sends mode as
-- "OCEAN" in capitals, so the filter ignores case (the first deploy on
-- 19 December 2026 kept 0 rows because it compared with 'ocean').
SELECT
  JSON_VALUE(data, '$.event_id') AS event_id,
  JSON_VALUE(data, '$.shipment_id') AS shipment_id,
  JSON_VALUE(data, '$.shipper_id') AS shipper_id,
  JSON_VALUE(data, '$.event_type') AS event_type,
  TIMESTAMP(COALESCE(JSON_VALUE(data, '$.event_time'), JSON_VALUE(data, '$.occurred_at'))) AS event_time,
  COALESCE(JSON_VALUE(data, '$.carrier'), JSON_VALUE(data, '$.carrier_code')) AS carrier,
  JSON_VALUE(data, '$.trade_lane') AS trade_lane,
  JSON_VALUE(data, '$.origin') AS origin,
  JSON_VALUE(data, '$.destination') AS destination,
  JSON_VALUE(data, '$.location') AS location,
  publish_time
FROM `${dataset}.ocean_events_raw`
WHERE UPPER(JSON_VALUE(data, '$.mode')) = 'OCEAN' OR JSON_VALUE(data, '$.mode') IS NULL
QUALIFY ROW_NUMBER() OVER (PARTITION BY JSON_VALUE(data, '$.event_id') ORDER BY publish_time) = 1
