# ADR 002: Pub/Sub, not Kafka, as the event broker for Nordic Home

## Status
Accepted

Date: 2026-12-09

## Context
Launch customer: **SHP02 Nordic Home**. Ocean only, 4 lanes, a few thousand shipment events a day. Targets: freshness **1 hour**, reliability **75% on time on every lane**, budget **$90 per month** (raised from $45 on 11 December 2026).

In the workshops I ran both brokers:
- **Kafka on GKE** (session 5) for ocean events: 3 brokers (Strimzi), replication factor 3, `min.insync.replicas=2`, retention 30 days, on one `e2-standard-4` node.
- **Pub/Sub** (session 6) for air events, behind an App Engine webhook, with ordering keys per shipment and 7-day retention.

Evidence:
- Kafka survived a broker failure without the producer noticing (`docs/kafka.md`). It also lets us replay the whole log, which session 8 used.
- Kafka needs its GKE node to run all month. The node plus the cluster fee is about **$115 to $190 per month** (`docs/cost-estimate.md`), 3 to 4 times the whole budget.
- After every scale-to-zero, Kafka needed manual work to come back: the Strimzi operator did not recreate the brokers until I restarted it, and the node's IP changed, so Dataflow timed out until the `vpc` listener was refreshed.
- Pub/Sub delivered duplicates (16 out of 401, `docs/pubsub.md`), so readers must deduplicate on `event_id`. That's equally true for Kafka in practice.

## Options considered
1. **Kafka on GKE for everything:** strong ordering per key, long replay, but an always-on cluster to pay for and run.
2. **Pub/Sub for everything:** serverless, pay per message, ordering keys per shipment, replay by `seek` within the retention window.
3. **Both** (the workshop platform): Kafka for ocean, Pub/Sub for air.

## Decision
We chose **Pub/Sub for all of Nordic Home's events (option 2)**, because:
- Nordic Home ships **ocean only**, at low volume. Pub/Sub costs cents a month at this volume, while Kafka's node alone costs more than twice the budget.
- Ordering keys on `shipment_id` give the same per-shipment ordering as Kafka's keyed partitions.
- Long replay is covered by keeping every raw message in **Cloud Storage** (a Cloud Storage subscription), which is cheaper than keeping 30 days in Kafka, and the batch rebuild reads from there (ADR 001, `docs/lambda-vs-kappa.md`).
- There's nothing to wake, patch or restart. No more broker or IP problems after a scale-to-zero.

## Consequences
- **Cost:** Pub/Sub, its BigQuery and Cloud Storage subscriptions: **under $5 per month**, instead of about $190 for Kafka on GKE.
- **Freshness:** events reach BigQuery within seconds through the BigQuery subscription, far inside 1 hour.
- **Complexity:** less to run. No cluster, no operator, no listeners. Duplicates are removed in SQL on `event_id`.
- **What gets harder:** replay from Pub/Sub itself is limited to the retention window (7 days), so the Cloud Storage archive becomes the source of truth for rebuilding. If volume grows by orders of magnitude, or many consumers need long independent replay, Kafka (or a managed Kafka service) should be reconsidered in a new ADR.
