# ADR 007: Survive a zone with regional managed services, survive a region by rebuilding from a dual-region archive

## Status
Proposed

Date: 2026-12-10

## Context
Shippers now pay for a service: the ops view must be available 99.5% of every month (about 3.6 hours of downtime a month). One zone going down must not take the platform down; losing a whole region may cost at most one hour of data, and we must say how long recovery takes. Today Kafka runs on a GKE cluster in one zone (europe-west3-a) and the raw archive is in one region. Budget: $45 per shipper per month on average.

## Options considered
1. **Regional GKE with Kafka across three zones:** keeps Kafka, but three nodes always on, about $350 a month before Dataflow.
2. **Managed regional services only (Pub/Sub, BigQuery, Cloud Run, Looker Studio) + dual-region archive; rebuild in a 2nd region if the 1st is lost:** cheap, but recovery after a region loss takes hours.
3. **Option 2 + a hot standby in a 2nd region:** a second copy of every table and service, kept up to date, ready to switch over in minutes. About twice the cost.

## Decision
We chose **option 2**:
- **Zone loss:** Pub/Sub is global, and BigQuery, Cloud Run and Cloud Storage are regional and spread across zones by Google. No part of v2 runs in a single zone, so a zone outage doesn't stop the ops view.
- **Region loss, data:** Pub/Sub writes events to a dual-region bucket every 5 minutes, and turbo replication copies them to the 2nd region within 15 minutes. At most about 20 minutes of events are lost, inside the 1-hour limit.
- **Region loss, recovery:** Terraform builds the platform in the 2nd region (environments from ADR 008), bronze → silver → gold is rebuilt from the archive, and the daily copy of the gold datasets is used until the rebuild finishes. Target: **about 4 hours**, tested once a quarter in staging.
- A region loss takes about 4 hours, more than a month's 3.6 hours. We tell the company this. Option 3 fits the budget (about $160 a month in total, against $1,125), so it is ready to switch on if the company or a shipper wants faster recovery. We don't pay for it by default: a zone loss is already covered, and a region loss is rare.

## Consequences
- **Cost:** dual-region archive and the daily gold copy add about $0.30 per shipper per month over a single region; v2 costs about $3.70 per shipper in total. Option 3 would roughly double that, to about $7.40, still well inside $45.
- **Freshness:** unchanged in normal operation. After a region loss, data is up to about 20 minutes behind, then catches up during the rebuild.
- **Complexity:** a quarterly recovery drill, and Terraform that can take the region as a variable.
- **What gets harder:** a region loss is a real outage of several hours. Contracts must say the 99.5% target covers zone failures and that a region loss is recovered within about 4 hours.
