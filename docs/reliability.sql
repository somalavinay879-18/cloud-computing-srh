-- Carrier reliability per day: of the ocean shipments that arrived, how many
-- reported a delay on the way. Spark runs it over the archive (Lambda),
-- BigQuery over the replayed events (Kappa).
WITH arrivals AS (
  SELECT carrier, shipment_id, DATE(event_time) AS arrival_date
  FROM events
  WHERE event_type = 'ARRIVED'
),
delayed AS (
  SELECT DISTINCT shipment_id
  FROM events
  WHERE event_type = 'DELAYED'
)
SELECT
  a.carrier,
  a.arrival_date,
  COUNT(DISTINCT a.shipment_id) AS shipments_arrived,
  COUNT(DISTINCT d.shipment_id) AS shipments_delayed,
  ROUND(
    (COUNT(DISTINCT a.shipment_id) - COUNT(DISTINCT d.shipment_id)) * 1.0
      / COUNT(DISTINCT a.shipment_id),
    3) AS on_time_share
FROM arrivals AS a
LEFT JOIN delayed AS d
  ON a.shipment_id = d.shipment_id
GROUP BY a.carrier, a.arrival_date
