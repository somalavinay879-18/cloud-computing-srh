# Cost estimate

Launch customer: SHP02 Nordic Home (budget $45 per month)

## What you've spent so far

From **Billing → Reports**: project `thematic-fort-515117-a6`, 16 November to 9 December 2026, grouped by **Service**, with **all savings and credits unticked**. The billing account is in euros. This project carries the platform from session 4 onwards; sessions 1 to 3 ran in an earlier project and are not included.

| Service | Spent so far | What it was |
|---|---|---|
| Compute Engine | €2.18 | The GKE node (e2-standard-4), only during workshops, scaled to 0 nodes in between |
| Kubernetes Engine | €17.07 | The GKE cluster management fee, billed every hour while the cluster exists, even with 0 nodes (normally covered by the free tier for one zonal cluster) |
| Dataflow | €0.21 | The live job (session 7) and the replay job (session 8), each running about 20 to 60 minutes |
| Dataproc | €0.00 | The `freight-spark` cluster, about 10 minutes in session 8 |
| BigQuery | €0.00 | Small tables and queries, inside the free tier |
| Cloud Storage | €0.00 | The raw archive (2 MB) and Dataflow staging files |
| Pub/Sub | €0.00 | Air events (session 6), a few hundred messages |
| App Engine | €0.00 | The webhook (session 6), scales to zero |
| Networking | €1.77 | Traffic between the node, Kafka, Dataflow workers and the internet |
| Cloud Monitoring | €0.09 | Metrics for the dashboard and the alert |
| **Total** | **€21.33** | All paid by the free-trial credit. The December forecast is about €50 if the cluster stays as it is |

The budget already sent its forecast warning: at this rate the project is on track to pass $45 in December, even though almost nothing runs between sessions. The cluster's management fee alone uses most of it.

## What it would cost for a month in production

Running every hour of a 30-day month (730 hours), as the workshops built it. Prices are approximate list prices for europe-west3 (Frankfurt), without credits; check them in the [pricing calculator](https://cloud.google.com/products/calculator).

| Part of your platform | What runs | Per month |
|---|---|---|
| GKE node for Kafka | 1 × e2-standard-4 (4 vCPU, 16 GB), 730 h, plus a 30 GB boot disk | about $115 |
| GKE cluster fee | 1 zonal Standard cluster, $0.10 per hour (the free tier covers one zonal cluster per billing account) | $73, or $0 with the free tier |
| Kafka storage | 3 × 10 GB persistent disks | about $5 |
| Dataflow (speed layer) | 1 streaming worker, e2-standard-2, 730 h, plus Streaming Engine | about $120 |
| Batch rebuild (Lambda) | BigQuery scheduled query over the archive, hourly, or Dataproc Serverless | under $5 |
| Pub/Sub, BigQuery, Cloud Storage, Monitoring | Small volumes: a few thousand events a day, a few GB stored | under $5 |
| Networking | Traffic between the parts | about $5 |
| **Total** | | **about $250 per month with the free tier, about $320 without** |

## Against the budget

- **Over by about $205 per month**, roughly 5 to 6 times Nordic Home's $45 budget.
- **The most expensive parts are the always-on compute:** the GKE node that runs Kafka and the Dataflow streaming worker, each above $100 per month. Together they deliver freshness in seconds, but Nordic Home only needs **1 hour**.
- **What I'd change first:** drop the always-on parts, as in my Lambda choice (`docs/lambda-vs-kappa.md`).
  - Ocean events go straight to **Pub/Sub** instead of Kafka on GKE. A **BigQuery subscription** writes them to the live table, and a **Cloud Storage subscription** keeps the raw archive. Both cost cents at this volume.
  - The reliability table is rebuilt by an **hourly BigQuery scheduled query** over the archive, using the same `reliability.sql` with the schema v2 fix.
  - Estimated total: **under $10 per month**, well inside $45.
- **What Nordic Home would lose:** freshness drops from seconds to up to an hour, which still meets their target. Kafka's long replay goes away, but the Cloud Storage archive can still rebuild any table. Windowed real-time aggregates in Dataflow go away, and Nordic Home doesn't need them.
