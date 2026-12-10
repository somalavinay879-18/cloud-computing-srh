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

## After
Write one line in the incident log: when it fired, the cause, and how long the data was stale.
