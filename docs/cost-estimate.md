# Cost estimate

Launch customer: SHP02 Nordic Home (budget $90 per month, raised from $45 on 11 December 2026)


**Assumption for every estimate in this file:** the company has used up all free trials, free credits and free tiers, so every service that runs is paid at list price from the first byte, and every design has to stay below the budget on that basis. Real spend below is shown with all credits unticked for the same reason. Where a product has no charge at all (not a free tier, simply no price), I say so and also show the paid option.

## What you've spent so far

From **Billing → Reports**: project `thematic-fort-515117-a6`, 16 November to 9 December 2026, grouped by **Service**, with **all savings and credits unticked**. The billing account is in euros. This project carries the platform from session 4 onwards; sessions 1 to 3 ran in an earlier project and are not included.

| Service | Spent so far | What it was |
|---|---|---|
| Compute Engine | €2.18 | The GKE node (e2-standard-4), only during workshops, scaled to 0 nodes in between |
| Kubernetes Engine | €17.07 | The GKE cluster management fee, billed every hour while the cluster exists, even with 0 nodes (paid in full: no free tier assumed) |
| Dataflow | €0.21 | The live job (session 7) and the replay job (session 8), each running about 20 to 60 minutes |
| Dataproc | €0.00 | The `freight-spark` cluster, about 10 minutes in session 8 |
| BigQuery | €0.00 | Small tables and queries, a few cents at list price |
| Cloud Storage | €0.00 | The raw archive (2 MB) and Dataflow staging files |
| Pub/Sub | €0.00 | Air events (session 6), a few hundred messages |
| App Engine | €0.00 | The webhook (session 6), scales to zero |
| Networking | €1.77 | Traffic between the node, Kafka, Dataflow workers and the internet |
| Cloud Monitoring | €0.09 | Metrics for the dashboard and the alert |
| **Total** | **€21.33** | Paid at the time by the free-trial credit; without credits it is what the company would pay in cash. The December forecast is about €50 if the cluster stays as it is |

The budget alert (set at $45 in session 10, before the budget rose to $90) already sent its forecast warning: at this rate the project is on track to pass $45 in December, even though almost nothing runs between sessions. The cluster's management fee alone uses most of it.

**Update, 14 December 2026:** I deleted the GKE cluster (`terraform destroy` in `sessions/04-docker-and-kubernetes-on-gke/starter`, 12 resources), so the cluster fee has stopped. Dataflow, Dataproc and VMs were already at zero. BigQuery, the Cloud Storage archive, Pub/Sub, the alert and the budget are kept; they cost cents a month. `terraform apply` in the same folder rebuilds the cluster in about 10 to 15 minutes.

## What it would cost for a month in production

Running every hour of a 30-day month (730 hours), as the workshops built it. Prices are approximate list prices for europe-west3 (Frankfurt), without credits; check them in the [pricing calculator](https://cloud.google.com/products/calculator).

| Part of your platform | What runs | Per month |
|---|---|---|
| GKE node for Kafka | 1 × e2-standard-4 (4 vCPU, 16 GB), 730 h, plus a 30 GB boot disk | about $115 |
| GKE cluster fee | 1 zonal Standard cluster, $0.10 per hour, paid in full | $73 |
| Kafka storage | 3 × 10 GB persistent disks | about $5 |
| Dataflow (speed layer) | 1 streaming worker, e2-standard-2, 730 h, plus Streaming Engine | about $120 |
| Batch rebuild (Lambda) | BigQuery scheduled query over the archive, hourly, or Dataproc Serverless | under $5 |
| Pub/Sub, BigQuery, Cloud Storage, Monitoring | Small volumes: a few thousand events a day, a few GB stored | under $5 |
| Networking | Traffic between the parts | about $5 |
| **Total** | | **about $320 per month** |

## Against the budget

- **Over by about $230 per month**, roughly 3.5 times Nordic Home's $90 budget.
- **The most expensive parts are the always-on compute:** the GKE node that runs Kafka and the Dataflow streaming worker, each above $100 per month. Together they deliver freshness in seconds, but Nordic Home only needs **1 hour**.
- **What I'd change first:** drop the always-on parts, as in my Lambda choice (`docs/lambda-vs-kappa.md`).
  - Ocean events go straight to **Pub/Sub** instead of Kafka on GKE. A **BigQuery subscription** writes them to the live table, and a **Cloud Storage subscription** keeps the raw archive. Both cost cents at this volume.
  - The reliability table is rebuilt by an **hourly BigQuery scheduled query** over the archive, using the same `reliability.sql` with the schema v2 fix.
  - Estimated total: **under $10 per month** at list price with no free tier (a few GB stored, hourly queries scanning a few MB each, a few thousand Pub/Sub messages a day, plus the freshness alert: $0.10 for its condition and well under $1 for the time series it reads), well inside $90.
- **What Nordic Home would lose:** freshness drops from seconds to up to an hour, which still meets their target. Kafka's long replay goes away, but the Cloud Storage archive can still rebuild any table. Windowed real-time aggregates in Dataflow go away, and Nordic Home doesn't need them.

## After the budget change (11 December 2026)

The course raised Nordic Home's launch budget from **$45 to $90 a month**, and set the redesign's average at **half the launch budget**. Compared with the new numbers:

| | Budget before | Budget now | My estimate | Fits? |
|---|---|---|---|---|
| **Platform (v1), workshop version, 24/7** | $45 | **$90** | about $320 | **No**, still about 3.5 times over. Kafka's node alone (about $115) or the Dataflow worker alone (about $120) is more than $90 |
| **Platform, my lighter design for Nordic Home** (`docs/architecture/nordic-home.md`) | $45 | **$90** | under $10 | **Yes**, it already fitted |
| **Redesign (v2), per shipper at 25** | $45 | **$45** (half of $90) | about $6.90 (after the board, below) | **Yes** |
| **Redesign (v2), all 25** | $1,125 | **$1,125** | about $173 (after the board, below) | **Yes** |

**Nothing in my design changes.** The redesign budget per shipper is the same as before, so there is no new room there. The platform budget doubled, but nothing I dropped fits into the extra $45: a Dataflow streaming worker or Kafka on GKE each costs more than the whole $90, and Nordic Home's 1-hour target doesn't need them. I keep ranking what comes now, later or not at all in `docs/redesign/impact.md`.

## Cost at 25 shippers (evolution brief)

The redesign in `docs/architecture/v2.md`, for 25 shippers and about four times today's events: roughly 100,000 events a day, 3 GB a month. List prices for europe-west3, checked on 11 December 2026 **without the free trial credit and without any free tier** (see the price check below). Every line is paid; nothing is assumed free.

| Part | Shared or per shipper | Per month, all 25 | Per shipper |
|---|---|---|---|
| Pub/Sub (2 topics, BigQuery + Cloud Storage subscriptions) | Per shipper (grows with events) | about $2 | $0.08 |
| Raw archive, dual-region with turbo replication | Per shipper | about $5 (grows about 3 GB a month) | $0.20 |
| BigQuery storage (bronze, silver, gold, predictions, scorecards) | Per shipper | about $3 | $0.12 |
| BigQuery queries (hourly gold rebuild, dashboards; the API reads from a cache, ADR 009) | Per shipper | about $25 | $1.00 |
| BigQuery ML (weekly training, daily predictions) | Shared | about $5 | $0.20 |
| Benchmark (daily) | Shared | about $1 | $0.04 |
| Gold copy in a 2nd region | Per shipper | about $2 | $0.08 |
| API Gateway + Cloud Run (1 instance always warm) | Shared | about $20 | $0.80 |
| Ops view (Looker Studio, no-cost edition; paid option below) | Shared | $0 | $0 |
| Monitoring, logging, alerts | Shared | about $10 | $0.40 |
| Dev and staging projects (small data, switched off when idle) | Shared | about $15 | $0.60 |
| Networking (API egress) | Per shipper | about $5 | $0.20 |
| **Total** | | **about $93** | **about $3.70** |

### Price check (11 December 2026, no free trial, no free tier)

| Part | List price used | How I got the monthly figure | Result |
|---|---|---|---|
| BigQuery queries | $6.25 per TiB scanned (on-demand, europe-west3) | About 4 TiB a month: hourly gold rebuild (720 runs) plus dashboards. The API is not a query per call: BigQuery bills at least 10 MB per table read, so 0.75 million direct calls would add about 7 TiB (about $45). The API reloads each shipper's small cache every 15 minutes instead: at most about 72,000 reloads a month for all 25, about $4 | about $25, plus at most $4 for the API cache |
| Cloud Run, 1 instance always warm | europe-west3 is Tier 2: idle min instance about $0.0000035 per vCPU-second and per GiB-second | 1 vCPU and 0.5 GiB for 2.6 million seconds a month | about $14 |
| API Gateway | $3 per million calls | About 0.75 million calls a month across 25 shippers | about $2.25 |
| API line in total | | Cloud Run + API Gateway + a little active time | about $17, inside the $20 I estimated |
| Raw archive, dual-region | Standard storage billed in both regions, plus turbo replication and write operations | About 18 GB after six months, written every 5 minutes per shipper | inside the $5 I estimated |
| BigQuery ML | Training and prediction billed as BigQuery processing | Training data is a few MB, retrained weekly | inside the $5 I estimated |
| Alerting policies | $0.10 per condition per month, plus $0.35 per million time series returned (charged since May 2026) | About 10 conditions in each of dev, staging and prod: 30 conditions, each returning about 1 time series a minute | about $3.50 |
| Cloud Logging | About $0.50 per GiB ingested, no free allotment assumed | About 5 GiB a month across the three environments | about $2.50 |
| Monitoring line in total | | Alerting + logging + dashboards | about $6, inside the $10 I estimated |
| Terraform state, container images | Cloud Storage and Artifact Registry storage | Under 1 GB each | a few cents, inside the dev and staging line |

**Result:** before the board, the total was **about $93 a month, about $3.70 per shipper** (raised to about $173 after the board, below). Nothing above relies on a free trial, credits or free tiers (for example 1 TiB of queries, 2 million Cloud Run and API calls, 10 GB of BigQuery storage, 50 GiB of logs): I counted all of them as used up. The figures that are still estimates are the volumes (TiB scanned, API calls, log GiB), not the prices.

### After the board (16 December): from $93 to about $173

At the board the lecturer said my estimate was too cheap: about 7% of the budget is not believable for a product sold to 25 shippers. I went through it again and changed three things. Each one buys something real:

| Change | Per month, all 25 | Why it's worth the money |
|---|---|---|
| v2 as above (API keeps 1 instance warm) | about $93 | |
| **Warm standby in a 2nd region** instead of the daily gold copy (ADR 007): a second BigQuery subscription into region 2, the hourly silver and gold rebuild running there too, and a standby API (minimum 0 instances) | +$40 − $2 = **+$38** | A region loss used to mean about 4 hours down, **more than the 3.6 hours a month that 99.5% allows**. With a warm standby the ops view switches to region 2 in minutes, so 99.5% holds even for a region loss. Breakdown: second rebuild queries $25, storage copy $3, second subscription $2, standby API $3, replication traffic $2, monitoring in region 2 $5 |
| **Costs I hadn't counted:** CI minutes for a private company repo ($10), Secret Manager, Artifact Registry, Cloud Scheduler and the Terraform state bucket ($3) | **+$13** | A real company pays for these every month |
| **Buffer, about 20%**, for growth and query mistakes | **+$29** | BigQuery queries are my least certain line: one dashboard scanning too much can multiply it |
| **Total** | **about $173** | **about $6.90 per shipper** |

- **Against the budget:** about $6.90 per shipper against $45, about 15% of the $1,125. Still far below the workshop platform's $320 for one shipper.
- **The 26th shipper:** its own events, storage, queries in both regions and API traffic, plus the buffer: **about $3.40 a month**.
- **What I'd still not buy:** Dataflow streaming (about $125 a month) or Kafka across three zones (about $350). Nordic Home's target is 1 hour, so seconds of freshness add cost without meeting a requirement.

### Strict case: a paid dashboard tool as well

Looker Studio's standard edition has no charge at all, so it is $0 above. If the company prefers to pay for everything it runs and buys **Looker Studio Pro** (content owned by the company, Google Cloud support), it costs **$9 per user per project per month**, billed for every licence, used or not.

| | Per month, all 25 | Per shipper |
|---|---|---|
| v2 after the board | about $173 | about $6.90 |
| Looker Studio Pro, 2 ops users per shipper (50 licences) | $450 | $18 |
| **Total, strict case** | **about $623** | **about $24.90** |

This case is judged per shipper only: with 50 paid licences no design for 25 shippers fits $90 in total, so for that reading the no-cost edition stays. Even in this case the platform stays **below the $45 average per shipper** (half of Nordic Home's $90), with about $500 a month of headroom across 25 shippers. A 26th shipper then adds about $3.40 + $18 = **about $21.40**.

- **Against the budget:** the brief allows half of Nordic Home's $90 launch budget as the average per shipper, so $45. After the board the platform is about $6.90 per shipper, about $950 a month below $1,125 for 25.
- **Why so far below the workshop platform:** the workshop version would cost about $320 a month for one shipper because of the always-on GKE node and Dataflow worker. v2 has no always-on compute except one small Cloud Run instance and the standby in region 2.
- **The 26th shipper adds** only its per-shipper parts: about **$3.40 a month** after the board (events, storage, its queries in both regions and API traffic, plus the buffer), and under an hour to onboard. The shared parts don't change.
- **Risk:** BigQuery queries are the biggest and least certain line. A shipper's dashboard refreshing every minute could multiply it. I'd cap it with a per-shipper quota and by labelling every job with `shipper`, so the bill shows who uses what.
