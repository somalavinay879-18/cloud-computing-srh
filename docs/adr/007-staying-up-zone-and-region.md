# ADR 007: Survive a zone with regional managed services, survive a region by rebuilding from a dual-region archive

## Status
Proposed. Changed after the board on 16 December 2026: from option 2 to option 3 with a warm standby.

Date: 2026-12-10, updated 2026-12-19

## Context
Shippers now pay for a service: the ops view must be available 99.5% of every month (about 3.6 hours of downtime a month). One zone going down must not take the platform down; losing a whole region may cost at most one hour of data, and we must say how long recovery takes. Today Kafka runs on a GKE cluster in one zone (europe-west3-a) and the raw archive is in one region. Budget: $45 per shipper per month on average.

## Options considered
1. **Regional GKE with Kafka across three zones:** keeps Kafka, but three nodes always on, about $350 a month before Dataflow.
2. **Managed regional services only (Pub/Sub, BigQuery, Cloud Run, Looker Studio) + dual-region archive; rebuild in a 2nd region if the 1st is lost:** cheap, but recovery after a region loss takes hours.
3. **Option 2 + a warm standby in a 2nd region:** a second BigQuery subscription and the same hourly rebuild in region 2, ready to switch over in minutes. I first guessed it would double the cost; counted line by line it is about $40 a month.

## Decision
We chose **option 3, a warm standby** (it was option 2 until the board):
- **Zone loss:** Pub/Sub is global, and BigQuery, Cloud Run and Cloud Storage are regional and spread across zones by Google. No part of v2 runs in a single zone, so a zone outage doesn't stop the ops view.
- **Region loss, data:** Pub/Sub is global and keeps unacknowledged messages for 7 days, and a second BigQuery subscription writes every event into bronze in the 2nd region (europe-west4). The dual-region archive is still there as the source for any rebuild. At most a few minutes of events are delayed, none lost.
- **Region loss, recovery:** the hourly silver and gold rebuild runs in both regions, so region 2's views are at most an hour old. The ops view and the API switch to region 2 in **minutes**, tested once a quarter in staging.
- **Why:** with option 2 a region loss took about 4 hours, more than a month's 3.6 hours, so 99.5% did not hold for a region loss. The board said my estimate was too cheap; this is the clearest thing the budget headroom should buy.

## Consequences
- **Cost:** about $40 a month for the standby (second rebuild queries $25, storage copy $3, second subscription $2, standby API $3, replication traffic $2, monitoring $5), replacing the $2 daily gold copy. With the other changes after the board, v2 is about $173 a month, $6.90 per shipper, well inside $45.
- **Freshness:** unchanged in normal operation. After a switch to region 2, the views are at most an hour old, inside the target.
- **Complexity:** a quarterly switch-over drill, Terraform that deploys the same stack to both regions, and alerts in both.
- **What gets harder:** two copies of the hourly jobs must stay identical; CI deploys both from the same module, and a daily check compares their row counts.
