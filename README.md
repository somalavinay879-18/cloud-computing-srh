# Freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures (k_ADSA_025), SRH Hamburg, winter 2026 · fork of [sham100768/cloud-computing-srh](https://github.com/sham100768/cloud-computing-srh)

**In short:** in the workshops I built the course's Lambda platform (**v1**) for one customer, Nordic Home. It worked, but running it 24/7 would cost about 3 times their budget, and Kafka ran in a single zone. For the evolution brief I propose **v2**: the same data flow for 25 shippers on managed services only (Pub/Sub, BigQuery, Cloud Storage, Cloud Run), for about **$79 a month for all 25 shippers ($3.16 each)**: under Nordic Home's $90 even as a total, and far under the $45 per shipper the brief allows.

## 1. The customer and the targets

**SHP02 Nordic Home** is a furniture chain that plans new store openings around container arrivals. It ships by sea only, on 4 lanes. A late ship means an empty showroom on opening day.

| Target | Nordic Home needs | v1, built and measured | v2, proposed for 25 shippers |
|---|---|---|---|
| Freshness | Data at most **1 hour** old | About **4 seconds** behind ([dataflow.md](docs/dataflow.md)) | Raw events in BigQuery within minutes, reliability tables rebuilt **hourly** |
| Reliability | **75% on time** on every lane | **3 of 4 lanes miss it**, driven by carriers HRZ, KST, NWL and ORS ([metrics.md](docs/metrics.md)). This is the carriers' performance, which the platform measures | A **predicted arrival** for every open container each morning, with a trust flag, and a **quarterly carrier scorecard** ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md), [ADR 006](docs/adr/006-immutable-quarterly-scorecard.md)) |
| Budget | **$90 a month** (was $45 until 11 Dec). At 25 shippers: **$45 per shipper** on average | €21.33 spent in the workshops; about **$320 a month** if run 24/7 with no free tier ([cost-estimate.md](docs/cost-estimate.md)) | About **$93 a month for all 25**, $3.70 per shipper; **$79** with the API scaling to zero, so under $90 even as a total. List prices, nothing free |
| Staying up | New in the brief: **99.5%** available | Kafka on one node in one zone | Survives a zone; after a region loss at most about 20 minutes of data lost, rebuilt in about 4 hours ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |

## 2. The architecture at a glance

### v1: what I built in the workshops

![Version 1 architecture](architecture/v1.png)

A **Lambda architecture**. The **speed layer** (top row) streams shipment events into BigQuery so ops sees containers at risk. The **batch layer** (bottom row) keeps every event in a raw archive and rebuilds the carrier reliability table from it. Red dashed boxes are what v2 removes.

### v2: what I propose for 25 shippers

![Version 2 architecture](docs/architecture/v2.png)

Follow the numbers: **(1)** a carrier event with its `shipper_id` goes into **Pub/Sub** (no Kafka, no cluster). **(2)** A BigQuery subscription writes it to **bronze**; scheduled SQL builds **silver** (schema v2 mapped to v1, duplicates removed) and **gold** (on-time per carrier, lane and day, every hour). **(3)** Each shipper reads only **its own dataset of views**. **(4)** Nordic Home's ops view reads those views. Every event is also kept in a **raw archive**, one folder per shipper, so any table can be rebuilt and one shipper can be deleted. The **new jobs** (predicted arrival, scorecard, benchmark) write only into the shippers' views. The boxed labels are Nordic Home's targets for each part.

**Removed:** Kafka, GKE, Dataflow, Dataproc. **Kept:** Pub/Sub, BigQuery, the raw archive, `reliability.sql`. **Added:** per-shipper archive and views, predictions, scorecard, benchmark, dev, staging and prod; the shipper API comes later ([ADR 009](docs/adr/009-shipper-api.md)).

## 3. Where to find everything

| Topic | Platform v1 (built) | Redesign v2 (proposed) |
|---|---|---|
| Diagram | [architecture/v1.png](architecture/v1.png) | [docs/architecture/v2.md](docs/architecture/v2.md) (picture, Mermaid and what changed) |
| Decisions (ADRs) | [001 Lambda](docs/adr/001-processing-pattern.md) · [002 Pub/Sub, not Kafka](docs/adr/002-pubsub-not-kafka.md) · [003 BigQuery, not Databricks](docs/adr/003-bigquery-not-databricks.md) | [004 25 shippers, isolation, deletion](docs/adr/004-multi-tenancy-and-deletion.md) · [005 predictions](docs/adr/005-predicted-arrival-bigquery-ml.md) · [006 scorecard](docs/adr/006-immutable-quarterly-scorecard.md) · [007 zones and regions](docs/adr/007-staying-up-zone-and-region.md) · [008 environments, CI/CD](docs/adr/008-environments-and-ci-cd.md) · [009 shipper API](docs/adr/009-shipper-api.md) · [010 benchmark](docs/adr/010-market-benchmark.md) |
| Requirements and trade-offs | [Lambda vs Kappa](docs/lambda-vs-kappa.md) · [week 3 notes](docs/week-3.md) | [Impact of the brief](docs/redesign/impact.md) |
| Cost | [cost-estimate.md](docs/cost-estimate.md), first half | [cost-estimate.md](docs/cost-estimate.md), "Cost at 25 shippers" and the price check |
| What-if (10× volume, 30% over budget) | [what-if.md](docs/what-if.md) | [what-if.md](docs/what-if.md) |
| Getting there without losing data | | [Migration plan](docs/redesign/migration-plan.md) |
| Report | [report.md](docs/report.md), sections 1 to 4 | [report.md](docs/report.md), section 5 |
| Running it | [Deploy and switch off](docs/runbooks/deploy-and-switch-off.md) · [Freshness alert runbook](docs/runbooks/freshness-alert.md) | |
| Prompts I used | [project/prompts](project/prompts/README.md) | |

### Hand-in checklist (from `project/marking.md`)

| Shyam asks for | Where it is |
|---|---|
| README, code and Terraform | This page, `sessions/*/starter`, CI green on every push |
| Report, max 4 pages, sections 1 to 5 | [docs/report.md](docs/report.md) |
| Updated architecture diagram | [docs/architecture/v2.md](docs/architecture/v2.md) |
| An ADR for each major change | ADRs 004 to 010 above |
| Cost estimate: per shipper at 25, and the 26th shipper | [cost-estimate.md](docs/cost-estimate.md): $79 in total, $3.16 each; the 26th adds about $1.70 |
| Migration plan without losing data | [migration-plan.md](docs/redesign/migration-plan.md) |
| Prompts folder | [project/prompts](project/prompts/README.md) |

### The six board questions, answered

| Question | Short answer | Details |
|---|---|---|
| 1. Follow one event | Pub/Sub → BigQuery bronze → silver → gold → the shipper's views → ops view | Section 2 above |
| 2. One choice and what I rejected | Pub/Sub, not Kafka: Kafka's node and cluster fee alone cost more than $90 | [ADR 002](docs/adr/002-pubsub-not-kafka.md) |
| 3. Ten times the volume | Not throughput but the BigQuery bill; rebuild only the last 3 days with a MERGE | [what-if.md](docs/what-if.md) |
| 4. 30% over budget | Cap the runaway query first; never the hourly gold rebuild | [what-if.md](docs/what-if.md) |
| 5. What answers the new requirement | Views per shipper, predictions, scorecard, benchmark, dev/staging/prod | [impact.md](docs/redesign/impact.md) |
| 6. Migration and its cost | Six weeks side by side, about $230 extra once; riskiest step is replacing Kafka and Dataflow | [migration-plan.md](docs/redesign/migration-plan.md) |

[docs/architecture/nordic-home.md](docs/architecture/nordic-home.md) is a step between the two: the lighter design I'd have run for Nordic Home alone, before the brief asked for 25 shippers.

## 4. What I learned from v1, and what v2 does about it

Built in my own project `thematic-fort-515117-a6` (europe-west3), sessions 1 to 10: Cloud Storage and BigQuery, an event generator and Kafka on GKE, an App Engine webhook into Pub/Sub, a Dataflow streaming job, a Dataproc Spark rebuild, a Databricks silver step, and monitoring.

| What I saw in v1 | What v2 does about it |
|---|---|
| €17.07 of my €21.33 was the GKE cluster fee while it had 0 nodes; 24/7 the platform would cost about $320 a month | No clusters at all: about **$79 a month for all 25** ([cost-estimate.md](docs/cost-estimate.md)). I deleted the GKE cluster on 14 Dec |
| Kafka ran on one node in europe-west3-a | Only regional or global services, and a dual-region archive ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |
| The stream dropped **86 schema v2 events**; only my Databricks silver step got all 727 shipments right | One silver step in BigQuery maps v2 to v1 for every shipper |
| 3 of 4 lanes miss 75%; NWL delivered 0 of 9 on KRPUS → USLGB | Predicted arrival per container, with a **trust flag** ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md)) |
| Built for one shipper, in one project, with IAM set by hand | Views per shipper, dev/staging/prod, changes only through CI ([ADR 004](docs/adr/004-multi-tenancy-and-deletion.md), [ADR 008](docs/adr/008-environments-and-ci-cd.md)) |

The details are in the [report](docs/report.md). The riskiest step of the move is replacing Kafka and Dataflow: old and new run side by side, counts are compared hourly against the archive, and rollback is pointing the ops view back ([migration plan](docs/redesign/migration-plan.md)).

## 5. Run v1 yourself

Step by step, with every command: [docs/runbooks/deploy-and-switch-off.md](docs/runbooks/deploy-and-switch-off.md). Always switch off Dataflow, Dataproc and the GKE nodes after use: they bill by the hour. The GKE cluster was deleted on 14 December 2026 to stop its hourly fee; step 3 of the runbook recreates it. CI (`.github/workflows/ci.yml`) checks Terraform and the Python tests on every push and pull request.

## 6. How we hear the platform has stopped being fresh

A Cloud Monitoring alert (Terraform in `sessions/10-production-readiness-and-project-lab/starter`) emails us when the oldest unread event in `air-events-dataflow` is older than **45 minutes**, below Nordic Home's 1-hour freshness target. Tested on 9 Dec 2026 with a 3-minute threshold: the email arrived about 9 minutes after the test event. What to do when it fires: [docs/runbooks/freshness-alert.md](docs/runbooks/freshness-alert.md). The budget alert was set at $45 per month in session 10 (Nordic Home's budget then; $90 since 11 Dec) and fired on 9 Dec with a forecast warning. Nordic Home ships by sea only, so a second alert on Dataflow `system_lag` is the next step.
