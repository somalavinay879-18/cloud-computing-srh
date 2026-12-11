# Session 6: air events through Pub/Sub

Webhook URL: https://thematic-fort-515117-a6.ey.r.appspot.com

## Response to the bad (OCEAN) request
```
HTTP/2 400 
content-type: application/json
x-cloud-trace-context: 04b3249957742b69ecce031766891cea;o=1
date: Wed, 02 Dec 2026 16:32:12 GMT
server: Google Frontend
content-length: 72

{"error":"only AIR events are accepted here; ocean events go to Kafka"}

```

## Duplicates (step 6)
```
+----------+--------------------+-----------------+
| messages | pubsub_message_ids | distinct_events |
+----------+--------------------+-----------------+
|      401 |                401 |             385 |
+----------+--------------------+-----------------+
```
401 messages, 401 Pub/Sub message IDs, 385 distinct events: 16 duplicates. Pub/Sub gives every duplicate its own message ID, so only event_id can find them. Readers must deduplicate on event_id (idempotency).

## Pub/Sub or Kafka for air events?
For my launch customer I would keep air events on Pub/Sub. It is fully managed and serverless: no brokers or disks to run, App Engine scales to zero, and we pay only per message, which suits the low and bursty air volume. Ordering keys keep each shipment's events in order, like Kafka's keyed partitions. Replay is weaker than Kafka (seek only within the 7-day retention we set up in advance), but that is enough for air events, while ocean events stay on Kafka where long replay matters.
