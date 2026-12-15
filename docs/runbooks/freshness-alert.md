# Runbook: "Platform not fresh" alert

**Fires when:** the oldest unread event in a Pub/Sub subscription is older than **45 minutes** (Nordic Home's target is 1 hour). Tested on 9 Dec 2026: the email arrived about 9 minutes after a test event.

## Check first (5 minutes)
1. **Is anything reading the subscription?** `gcloud pubsub subscriptions describe air-events-dataflow`, and the dashboard's "oldest unacked message" chart. If it climbs steadily, the reader has stopped.
2. **Is the reader running?** `gcloud dataflow jobs list --region europe-west3 --status=active`. Empty means the pipeline was stopped or failed.
3. **Was it a test event?** If someone published a drill message, clear it: `gcloud pubsub subscriptions seek air-events-dataflow --time=$(date -u +%Y-%m-%dT%H:%M:%SZ)`.

## Fix
- **Pipeline stopped:** relaunch it (`sessions/07-dataflow/starter/pipeline/run-on-dataflow.sh`). Kafka path: first check the GKE node is up and the Kafka address matches the node IP (a stale IP made Dataflow time out in session 8).
- **Pipeline running but behind:** check its `system_lag` in Monitoring; if it keeps growing, add a worker.
- **Nothing obvious after 30 minutes:** tell Nordic Home's ops team that the live view may be up to 1 hour old, and escalate.

## Ocean path (my Nordic Home design, `platform/`)

Two alerts, both at 45 minutes:
- **"Ocean events are waiting":** events reach Pub/Sub, but the BigQuery subscription isn't writing them.
  1. `gcloud pubsub subscriptions describe ocean-events-to-bigquery` shows its state. A state other than `ACTIVE` names the problem, often a missing permission on the table.
  2. Check the dead-letter topic: `gcloud pubsub subscriptions pull ocean-events-dead-letter-debug --limit 5`. Events there were rejected by BigQuery, usually a schema change.
  3. Fix the permission or the schema with `terraform apply` in `platform/`. Events wait in Pub/Sub for 7 days, so none are lost.
- **"No ocean events arriving":** nothing reaches Pub/Sub, so there is no backlog for the first alert to see.
  1. Is the carrier feed (or the generator, in a test) still publishing? Ask the carrier's integration contact.
  2. Tell Nordic Home's ops team that the live view stops at the time of the newest event: `bq query --use_legacy_sql=false 'SELECT * FROM freight.ocean_freshness'`.

## After
Write one line in the incident log: when it fired, the cause, and how long the data was stale.
