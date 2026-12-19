# Freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures (k_ADSA_025) · SRH University Hamburg · winter 2026

[![CI](https://github.com/somalavinay879-18/cloud-computing-srh/actions/workflows/ci.yml/badge.svg)](https://github.com/somalavinay879-18/cloud-computing-srh/actions/workflows/ci.yml)

**Contents:** [1 Customer](#1-the-customer-and-the-targets) · [2 Architecture](#2-the-architecture) · [3 Lessons](#3-what-i-learned-from-v1-and-what-v2-does-about-it) · [4 Cost](#4-what-it-costs) · [5 Hand-in](#5-the-hand-in-against-the-marking) · [6 Board questions](#6-the-six-board-questions-answered) · [7 Find everything](#7-where-to-find-everything) · [8 My design, built](#8-my-design-for-nordic-home-built) · [9 Run v1](#9-run-v1-yourself) · [10 Freshness alerts](#10-how-we-hear-the-platform-has-stopped-being-fresh)

Nordic Home is a furniture chain that plans new store openings around container arrivals: a late ship means an empty showroom on opening day. In the workshops I built and measured a Lambda platform for it (**v1**). For the evolution brief I propose **v2**: the same data flow for 25 shippers, on managed services only, with no clusters.

| | v1: built and measured | v2: proposed for 25 shippers |
|---|---|---|
| **Freshness** (target 1 hour) | about **4 seconds** behind | raw events **under 1 second** behind (measured 19 Dec), tables rebuilt **hourly** |
| **Cost** (budget $90; $45 per shipper at 25) | about **$320 a month** if run 24/7 | about **$173 a month for all 25**, $6.90 per shipper (raised after the board) |
| **Staying up** (target 99.5%) | Kafka on one node, one zone | survives a zone; a region loses at most about 20 minutes of data |
| **Shippers** | one, set up by hand | 25, each sees only its own data; one Terraform module call to add one |

All costs are list prices with no free trial, credits or free tier ([cost-estimate.md](docs/cost-estimate.md)).

## 1. The customer and the targets

**SHP02 Nordic Home** ships by sea only, on 4 lanes: NLRTM → USHOU, DEHAM → USNYC, KRPUS → USLGB and SGSIN → BEANR.

| Target | Nordic Home needs | v1, built and measured | v2, proposed for 25 shippers |
|---|---|---|---|
| Freshness | Data at most **1 hour** old | About **4 seconds** behind ([dataflow.md](docs/dataflow.md)) | Raw events in BigQuery **under 1 second** behind (measured on my design, 19 Dec), reliability tables rebuilt **hourly** |
| Reliability | **75% on time** on every lane | **3 of 4 lanes miss it**, driven by carriers HRZ, KST, NWL and ORS ([metrics.md](docs/metrics.md)). The platform measures the carriers; it can't make them faster | A **predicted arrival** for every open container each morning, with a trust flag, and a **quarterly carrier scorecard** ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md), [ADR 006](docs/adr/006-immutable-quarterly-scorecard.md)) |
| Budget | **$90 a month** (was $45 until 11 Dec). At 25 shippers: **$45 per shipper** on average | €21.33 spent in the workshops; about **$320 a month** if run 24/7 | About **$173 a month for all 25**, $6.90 per shipper, about 15% of the $1,125, including a warm standby and a 20% buffer ([cost-estimate.md](docs/cost-estimate.md)) |
| Staying up | New in the brief: **99.5%** available | Kafka on one node in one zone | Survives a zone; a **warm standby in a 2nd region** switches over in minutes after a region loss, so 99.5% holds ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |

## 2. The architecture

### v1: what I built in the workshops

![Version 1 architecture](architecture/v1-built.png)

A **Lambda architecture**. The **speed layer** (top row) streams shipment events into BigQuery so ops sees containers at risk. The **batch layer** (bottom row) keeps every event in a raw archive and rebuilds the carrier reliability table from it. Red dashed boxes are what v2 removes, and the red box says why. The line under the frame shows what each part would cost if it ran 24/7: about $320 a month, against Nordic Home's $90.

### v2: what I propose for 25 shippers

![Version 2 architecture](docs/architecture/v2-proposed.png)

Follow the numbers, one event from start to finish:

1. A carrier event arrives with its `shipper_id` and goes into **Pub/Sub**: no Kafka, no cluster to run. An event BigQuery refuses goes to a **dead-letter topic**, so none is lost silently.
2. A BigQuery subscription writes it to **bronze** within seconds (under 1 second in my test). A Cloud Storage subscription also keeps it in the **raw archive**, one folder per shipper.
3. Scheduled SQL builds **silver**: schema v2 mapped to v1, duplicates removed.
4. Every hour, **gold** gets the on-time rate per carrier, lane and day.
5. Each shipper reads only **its own dataset of views**.
6. Nordic Home's **ops view** reads those views. Larger shippers will pull the same data through the **API**, which comes later (dashed).

The new jobs (predicted arrival, quarterly scorecard, market benchmark) write only into the shippers' views. The green labels are the target each part must meet. The line under the frame breaks the $173 down by part, against a budget of **$45 per shipper, $1,125 for all 25**. A larger version, the same diagram as Mermaid text and what changed: [docs/architecture/v2.md](docs/architecture/v2.md).

## 3. What I learned from v1, and what v2 does about it

Built in my own project `thematic-fort-515117-a6` (europe-west3), sessions 1 to 10: Cloud Storage and BigQuery, an event generator and Kafka on GKE, an App Engine webhook into Pub/Sub, a Dataflow streaming job, a Dataproc Spark rebuild, a Databricks silver step, and monitoring.

| What I saw in v1 | What v2 does about it |
|---|---|
| €17.07 of my €21.33 was the GKE cluster fee while it had 0 nodes; 24/7 the platform would cost about $320 a month | No clusters at all: about **$173 a month for all 25**, standby and buffer included. I deleted the GKE cluster on 14 Dec |
| Kafka ran on one node in europe-west3-a | Only regional or global services, and a dual-region archive ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |
| The stream dropped **86 schema v2 events**; only my Databricks silver step got all 727 shipments right | One silver step in BigQuery maps v2 to v1 for every shipper |
| 3 of 4 lanes miss 75%; NWL delivered 0 of 9 on KRPUS → USLGB | Predicted arrival per container, with a **trust flag** ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md)) |
| Built for one shipper, in one project, with IAM set by hand | Views per shipper, dev/staging/prod, changes only through CI ([ADR 004](docs/adr/004-multi-tenancy-and-deletion.md), [ADR 008](docs/adr/008-environments-and-ci-cd.md)) |

The riskiest step of the move is replacing Kafka and Dataflow: old and new run side by side, counts are compared hourly against the archive, and rollback is pointing the ops view back ([migration plan](docs/redesign/migration-plan.md)).

## 4. What it costs

List prices for europe-west3, with every free trial, credit and free tier counted as used up.

| | Per month | Against the budget |
|---|---|---|
| v1 as built, if run 24/7 | about $320 | 3.5 times Nordic Home's $90: Kafka's node (about $115) and the Dataflow worker (about $120) each cost more than the whole budget |
| My lighter design for Nordic Home alone ([nordic-home.md](docs/architecture/nordic-home.md), built in [`platform/`](platform)) | under $10 | well inside $90 |
| **v2 for 25 shippers** (after the board) | **about $173**, $6.90 per shipper | about 15% of the $1,125 budget for 25 ($45 per shipper); includes a warm standby, uncounted tools and a 20% buffer |
| One more shipper (the 26th) | about +$3.40 | onboarding in under an hour |

The biggest and least certain line is BigQuery queries. If the volume grows ten times, an incremental rebuild of the last 3 days keeps it small ([what-if.md](docs/what-if.md)).

## 5. The hand-in, against the marking

Mapped to the criteria in [`project/marking.md`](project/marking.md) (updated 16 December 2026).

| Criterion (weight) | What I hand in | Where it is |
|---|---|---|
| It works and meets the targets (10%) | Runs from Terraform; every target measured: freshness about 4 s (workshop platform) and under 1 s (my design, deployed 19 Dec), reliability 1 of 4 lanes at 75% (the carriers), budget €21.33 spent and about $320 if run 24/7; each miss explained with a fix | Terraform in `sessions/*/starter` and my design in [`platform/`](platform), CI green on every push; the targets table in [report section 4](docs/report.md#4-meeting-the-targets-freshness-reliability-budget) |
| Report sections 1 to 4 (30%) | 4 pages ([PDF](docs/Report-Vinay-Somala-SHP02.pdf)): v1 diagram, my 3 biggest choices with what I rejected, 3 real problems (saw, cause, changed), a targets table | [docs/report.md](docs/report.md) |
| Diagram and ADRs (5%) | v2 diagram showing what changed and the cost of each part; an ADR for each change, tied to the brief | [v2 diagram](docs/architecture/v2.md), ADRs 004 to 010 below |
| Cost and migration plan (5%) | $173 a month for 25 ($6.90 per shipper, against $45 and $1,125 in total), +$3.40 for one more; six weeks side by side, no data lost | [cost-estimate.md](docs/cost-estimate.md), [migration-plan.md](docs/redesign/migration-plan.md) |
| Report section 5 (5%) | The redesign, the riskiest step and its rollback, and what I changed after the board | [report section 5](docs/report.md#5-the-redesign) |
| The board (35%) | 10-minute talk on 16 December, then questions | The six board questions, answered below · final slides: [PPTX](docs/Vinay-Somala-Nordic-Home-final.pptx) |
| Prompts folder | The key prompts I used, and what I changed in each answer | [project/prompts](project/prompts/README.md) |

## 6. The six board questions, answered

| Question | Short answer | Details |
|---|---|---|
| 1. Follow one event | Pub/Sub → bronze → silver → gold → the shipper's views → ops view | Section 2 |
| 2. One choice, and what I rejected | Pub/Sub, not Kafka: Kafka's node and cluster fee alone cost more than $90 | [ADR 002](docs/adr/002-pubsub-not-kafka.md) |
| 3. Ten times the volume | Not throughput but the BigQuery bill; rebuild only the last 3 days with a MERGE | [what-if.md](docs/what-if.md) |
| 4. 30% over budget | Cap the runaway query first; never the hourly gold rebuild | [what-if.md](docs/what-if.md) |
| 5. What answers the new requirement | Views per shipper, predictions, scorecard, benchmark, dev/staging/prod | [impact.md](docs/redesign/impact.md) |
| 6. Migration, and its cost | Six weeks side by side, about $230 extra once; riskiest step is replacing Kafka and Dataflow | [migration-plan.md](docs/redesign/migration-plan.md) |

## 7. Where to find everything

| Topic | Platform v1 (built) | Redesign v2 (proposed) |
|---|---|---|
| Diagram | [architecture/v1-built.png](architecture/v1-built.png) | [docs/architecture/v2.md](docs/architecture/v2.md) |
| Decisions (ADRs) | [001 Lambda](docs/adr/001-processing-pattern.md) · [002 Pub/Sub, not Kafka](docs/adr/002-pubsub-not-kafka.md) · [003 BigQuery, not Databricks](docs/adr/003-bigquery-not-databricks.md) | [004 25 shippers, isolation, deletion](docs/adr/004-multi-tenancy-and-deletion.md) · [005 predictions](docs/adr/005-predicted-arrival-bigquery-ml.md) · [006 scorecard](docs/adr/006-immutable-quarterly-scorecard.md) · [007 zones and regions](docs/adr/007-staying-up-zone-and-region.md) · [008 environments, CI/CD](docs/adr/008-environments-and-ci-cd.md) · [009 shipper API](docs/adr/009-shipper-api.md) · [010 benchmark](docs/adr/010-market-benchmark.md) |
| Requirements and trade-offs | [Lambda vs Kappa](docs/lambda-vs-kappa.md) · [week 3 notes](docs/week-3.md) | [Impact of the brief](docs/redesign/impact.md) |
| Cost | [cost-estimate.md](docs/cost-estimate.md), first half | [cost-estimate.md](docs/cost-estimate.md), "Cost at 25 shippers" |
| What-if (10× volume, 30% over budget) | [what-if.md](docs/what-if.md) | [what-if.md](docs/what-if.md) |
| Getting there without losing data | | [Migration plan](docs/redesign/migration-plan.md) |
| Report | [report.md](docs/report.md), sections 1 to 4 | [report.md](docs/report.md), section 5 |
| Running it | [Deploy and switch off](docs/runbooks/deploy-and-switch-off.md) · [Freshness alert runbook](docs/runbooks/freshness-alert.md) · [My design in Terraform](platform) | |
| Risks | | [Riskiest step and other risks](docs/redesign/migration-plan.md) |
| Prompts I used | [project/prompts](project/prompts/README.md) | |

[docs/architecture/nordic-home.md](docs/architecture/nordic-home.md) is a step between the two: the lighter design I'd have run for Nordic Home alone, before the brief asked for 25 shippers.

## 8. My design for Nordic Home, built

The lighter design ([nordic-home.md](docs/architecture/nordic-home.md)) is in Terraform in [`platform/`](platform): ocean events go from Pub/Sub straight into BigQuery through a BigQuery subscription, with no Kafka, Dataflow or Dataproc, so nothing bills by the hour.

| Part | What it does |
|---|---|
| Topic `ocean-events`, 7 days of retention | Carrier feeds publish here; events can be replayed for a week |
| Subscription `ocean-events-to-bigquery` | Writes every event into `ocean_events_raw` within seconds; events BigQuery rejects go to a dead-letter topic |
| Subscription `ocean-events-to-archive` | Keeps every event in the raw bucket, so any table can be rebuilt |
| View `ocean_events_clean` | One row per `event_id`, and the partner feed's `carrier_code` and `occurred_at` mapped to ours |
| View `ocean_freshness` | Minutes since the newest ocean event arrived |
| Two alerts at 45 minutes | "Ocean events are waiting" and "No ocean events arriving" ([runbook](docs/runbooks/freshness-alert.md)) |
| Budget | $90, emails at 50% and 90% and when the forecast passes 100% |

**Tested on 19 December 2026:** 22 resources from Terraform; 760 events over 6 minutes, 15 of 15 checks under 1 second behind, 34 duplicates removed (726 events), archive written ([platform-test.md](docs/platform-test.md)). The test found a bug: the clean view compared `mode` with `'ocean'`, but events say `OCEAN`. It's fixed. To measure yourself, run [`platform/measure_freshness.sh`](platform/measure_freshness.sh) after `apply`, then `terraform destroy`.

Deploy it after sessions 1 and 2 (raw bucket, dataset `freight`): in `platform/`, copy `terraform.tfvars.example` to `terraform.tfvars`, fill it in, then `terraform init && terraform apply`. Don't also apply session 10's starter: you would get two budgets.

## 9. Run v1 yourself

Step by step, with every command: [docs/runbooks/deploy-and-switch-off.md](docs/runbooks/deploy-and-switch-off.md). Always switch off Dataflow, Dataproc and the GKE nodes after use: they bill by the hour. The GKE cluster was deleted on 14 December 2026 to stop its hourly fee; step 3 of the runbook recreates it. CI (`.github/workflows/ci.yml`) checks Terraform and the Python tests on every push and pull request.

## 10. How we hear the platform has stopped being fresh

Nordic Home needs data at most **1 hour** old, so every freshness alert fires at **45 minutes**, leaving 15 minutes to act. What to do when one fires: [docs/runbooks/freshness-alert.md](docs/runbooks/freshness-alert.md).

| Alert | Watches | Where | Status |
|---|---|---|---|
| Events are waiting | Oldest unread event in `air-events-dataflow` | `sessions/10-production-readiness-and-project-lab/starter` | **Tested 9 Dec 2026** with a 3-minute threshold: the email arrived about 9 minutes after the test event |
| Ocean events are waiting | Oldest unread event in `ocean-events-to-bigquery` | [`platform/`](platform) | Deployed 19 Dec; not fired in the test |
| No ocean events arriving | No messages published to `ocean-events` at all, which a backlog alert can't see | [`platform/`](platform) | Deployed 19 Dec; not fired in the test |
| Budget | Spend against $90, emails at 50%, 90% and forecast 100% | session 10 and [`platform/`](platform) | **Fired 9 Dec** with a forecast warning (set at $45 then; $90 since 11 Dec) |

Nordic Home ships by sea only, so the ocean alerts in `platform/` are the ones that matter for this customer; the air alert from session 10 proved the alerting works end to end.
