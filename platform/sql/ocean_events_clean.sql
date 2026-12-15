-- One row per ocean event. Duplicates (the same event_id sent twice) are
-- removed, keeping the first one Pub/Sub delivered. The partner feed's field
-- names (carrier_code, occurred_at) are mapped to ours, so its events land
-- under the right carrier instead of NULL.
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
WHERE JSON_VALUE(data, '$.mode') = 'ocean' OR JSON_VALUE(data, '$.mode') IS NULL
QUALIFY ROW_NUMBER() OVER (PARTITION BY JSON_VALUE(data, '$.event_id') ORDER BY publish_time) = 1
