# What-if questions: 10× the volume, and 30% over budget

Board questions 3 and 4, answered for my design. Launch customer **SHP02 Nordic Home**: freshness **1 hour**, **75% on time on every lane**, launch budget **$90 a month**, and at 25 shippers **$45 per shipper on average** ($1,125 a month). Costs use the list prices checked on 11 December 2026 without the free trial or free tiers (`docs/cost-estimate.md`). Volumes are estimates, not load tests.

## 1. Nordic Home's volume goes up 10 times

Today Nordic Home sends a few thousand events a day. Ten times that is about **40,000 events a day, under 1 event a second on average**.

### What runs out first

| Platform | What runs out first | Evidence | What I change | Rough cost |
|---|---|---|---|---|
| **v1, the workshop platform** | **CPU quota, then the single Kafka node.** The trial's 8-vCPU quota already stopped the GKE node (4 vCPU), Dataproc and a Dataflow job running together. At 10×, Dataflow wants a 2nd worker and Kafka a bigger node, and there is no quota left | Hit in sessions 7 and 8 (`docs/report.md`, section 2) | Raise the quota, and move Kafka to a regional cluster with 3 nodes | Kafka across 3 zones alone is about $350 a month (ADR 007), plus a 2nd Dataflow worker: $450+ a month, 5× the $90 budget. This is why v2 drops Kafka, GKE, Dataflow and Dataproc |
| **v2, my redesign** | **Not throughput, the BigQuery bill.** Pub/Sub and its BigQuery subscription handle far more than 1 event a second with no servers to size. What grows is the hourly gold rebuild: if it rescans the whole history, 10× the events means about 10× the bytes scanned, every hour | BigQuery queries are already my biggest line: $25 a region, before the buffer (`docs/cost-estimate.md`) | **Rebuild only the last 3 days of partitions each hour** (late events land there) with a `MERGE` into gold, instead of rescanning everything. Tables are already partitioned by day and clustered by `shipper_id` | Nordic Home's share of queries: about $1 → **$10** a month without the change, about **$2** with it. Its total stays about **$5** a month, far inside $45 |

### If all 25 shippers grow 10 times

Queries go from about $25 to about $250 a month in each region with full rescans, so the platform goes from **$173 to about $710** ($28 per shipper, with the buffer). With the incremental rebuild it is about **$240** ($9.50 per shipper). Both are inside $1,125. The next things to watch are the API (cap Cloud Run's maximum instances and keep the per-shipper quota) and Pub/Sub, which stays under $5.

## 2. This month's bill comes in 30% over budget

**30% over budget means about $1,460 a month** for 25 shippers, against my estimate of $173. My design can only get there by accident, almost always a query that scans far too much: for example a dashboard reading raw bronze every minute.

**Step 0, find it (same day):** every BigQuery job carries a `shipper` label, and the budget alerts from session 10 (50%, 90% and 100%) show the day it started. The billing report split by label shows which shipper and which query.

**Then cut, in this order:**

| Order | What I cut | Saves | What Nordic Home loses |
|---|---|---|---|
| 1 | **Cap the runaway query:** a custom BigQuery quota on bytes scanned per day per project, and point the dashboard at gold instead of bronze | Most of the overspend | Nothing. The same numbers, read from a smaller table |
| 2 | **Switch dev and staging off when idle**, and run them on 1 day of sample data | up to $15 | Nothing. Changes take a little longer to test |
| 3 | **Cloud Run API: minimum instances 0** instead of the 1 warm instance I keep since the board (ADR 009) | about $14 | The first API call after a quiet spell waits a few seconds |
| 4 | **Warm standby: rebuild in the 2nd region every 6 hours** instead of hourly (ADR 007; its rebuild queries are about $25 a month) | about $20 | After a region loss, the standby is up to 6 hours old until it catches up; the switch-over itself still takes minutes |
| **Never** | **The hourly gold rebuild** | | It is what keeps Nordic Home inside its 1-hour freshness target. If it must go, I ask Nordic Home first |

**The same question for v1:** the workshop platform at about $320 a month is already about 3.5 times over Nordic Home's $90. I would cut the Dataflow streaming worker first (about $120) and write events with a Pub/Sub BigQuery subscription instead. Nordic Home loses freshness in seconds, which they don't need (their target is 1 hour). Then Kafka on GKE (about $115) for Pub/Sub, losing Kafka's 30-day replay, which the Cloud Storage archive replaces.
