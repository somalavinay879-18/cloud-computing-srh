# Freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures (k_ADSA_025), SRH Hamburg, winter 2026 · fork of [sham100768/cloud-computing-srh](https://github.com/sham100768/cloud-computing-srh)

**In short:** in the workshops I built the course's Lambda platform (**v1**) for one customer, Nordic Home. It worked, but running it 24/7 would cost about 3 times their budget, and Kafka ran in a single zone. For the evolution brief I propose **v2**: the same data flow for 25 shippers on managed services only (Pub/Sub, BigQuery, Cloud Storage, Cloud Run), for about **$3.70 per shipper a month** against $45.

## 1. The customer and the targets

**SHP02 Nordic Home** is a furniture chain that plans new store openings around container arrivals. It ships by sea only, on 4 lanes. A late ship means an empty showroom on opening day.

| Target | Nordic Home needs | v1, built and measured | v2, proposed for 25 shippers |
|---|---|---|---|
| Freshness | Data at most **1 hour** old | About **4 seconds** behind ([dataflow.md](docs/dataflow.md)) | Raw events in BigQuery within minutes, reliability tables rebuilt **hourly** |
| Reliability | **75% on time** on every lane | **3 of 4 lanes miss it**, driven by carriers HRZ, KST, NWL and ORS ([metrics.md](docs/metrics.md)). This is the carriers' performance, which the platform measures | A **predicted arrival** for every open container each morning, with a trust flag, and a **quarterly carrier scorecard** ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md), [ADR 006](docs/adr/006-immutable-quarterly-scorecard.md)) |
| Budget | **$90 a month** (was $45 until 11 Dec). At 25 shippers: **$45 per shipper** on average | €21.33 spent in the workshops; about **$250 to $320 a month** if run 24/7 ([cost-estimate.md](docs/cost-estimate.md)) | About **$93 a month for all 25**, $3.70 per shipper, at list prices without free tiers |
| Staying up | New in the brief: **99.5%** available | Kafka on one node in one zone | Survives a zone; after a region loss at most about 20 minutes of data lost, rebuilt in about 4 hours ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |

## 2. The architecture at a glance

### v1: what I built in the workshops

![Version 1 architecture](architecture/v1.png)

A **Lambda architecture**. The **speed layer** (top row) streams shipment events into BigQuery so ops sees containers at risk. The **batch layer** (bottom row) keeps every event in a raw archive and rebuilds the carrier reliability table from it. Red dashed boxes are what v2 removes.

### v2: what I propose for 25 shippers

![Version 2 architecture](docs/architecture/v2.png)

Read it left to right:

1. **Ingest:** carrier events (each with a `shipper_id`) go into **Pub/Sub**. No Kafka, no cluster.
2. **Store:** Pub/Sub writes every event to **BigQuery bronze** and to a **raw archive** in Cloud Storage, one folder per shipper, copied to a second region.
3. **Clean and compute:** scheduled SQL turns bronze into **silver** (schema v2 mapped to v1, duplicates removed) and **gold** (on-time per carrier, lane and day, hourly). No Dataflow, no Dataproc.
4. **New jobs:** predicted arrival (BigQuery ML, 06:00 daily), the quarterly scorecard and the market benchmark.
5. **Serve:** each shipper gets **one dataset of views**, filtered on its `shipper_id`. Its dashboard and API key can read only that dataset, so no shipper sees another's data.

**Removed:** Kafka, GKE, Dataflow, Dataproc (always on, or in a single zone). **Kept:** Pub/Sub, BigQuery, the raw archive and `reliability.sql`. **Added:** per-shipper archive and views, predictions, scorecard, benchmark, shipper API, dev, staging and prod.

## 3. Where to find everything

| Topic | Platform v1 (built) | Redesign v2 (proposed) |
|---|---|---|
| Diagram | [architecture/v1.png](architecture/v1.png) | [docs/architecture/v2.md](docs/architecture/v2.md) (picture, Mermaid and what changed) |
| Decisions (ADRs) | [001 Lambda](docs/adr/001-processing-pattern.md) · [002 Pub/Sub, not Kafka](docs/adr/002-pubsub-not-kafka.md) · [003 BigQuery, not Databricks](docs/adr/003-bigquery-not-databricks.md) | [004 25 shippers, isolation, deletion](docs/adr/004-multi-tenancy-and-deletion.md) · [005 predictions](docs/adr/005-predicted-arrival-bigquery-ml.md) · [006 scorecard](docs/adr/006-immutable-quarterly-scorecard.md) · [007 zones and regions](docs/adr/007-staying-up-zone-and-region.md) · [008 environments, CI/CD](docs/adr/008-environments-and-ci-cd.md) |
| Requirements and trade-offs | [Lambda vs Kappa](docs/lambda-vs-kappa.md) · [week 3 notes](docs/week-3.md) | [Impact of the brief](docs/redesign/impact.md) |
| Cost | [cost-estimate.md](docs/cost-estimate.md), first half | [cost-estimate.md](docs/cost-estimate.md), "Cost at 25 shippers" and the price check |
| What-if (10× volume, 30% over budget) | [what-if.md](docs/what-if.md) | [what-if.md](docs/what-if.md) |
| Getting there without losing data | | [Migration plan](docs/redesign/migration-plan.md) |
| Report | [report.md](docs/report.md), sections 1 to 4 | [report.md](docs/report.md), section 5 |
| Running it | [Freshness alert runbook](docs/runbooks/freshness-alert.md) | |
| Prompts I used | [project/prompts](project/prompts/README.md) | |

[docs/architecture/nordic-home.md](docs/architecture/nordic-home.md) is a step between the two: the lighter design I'd have run for Nordic Home alone, before the brief asked for 25 shippers.

## 4. v1 in detail

Built step by step in my own project `thematic-fort-515117-a6`, region europe-west3.

| Layer | What I built | Session |
|---|---|---|
| Batch: storage | Raw bucket in Cloud Storage, BigQuery dataset `freight`, bookings, rates and schedules loaded | 1 to 2 |
| Speed: ocean events | Event generator on GKE, Kafka (Strimzi) on GKE, topic `ocean-events` | 4 to 5 |
| Speed: air events | App Engine webhook into Pub/Sub `air-events` (the course's air path; Nordic Home ships by sea only) | 6 |
| Speed: processing | Dataflow streaming job: parse, deduplicate, window, write to BigQuery `live_events` and a raw copy to Cloud Storage | 7 |
| Batch: rebuild | Dataproc Spark rebuilds `carrier_reliability_batch` from the archive | 8 |
| Batch: cleaning | Databricks silver step, the only one that got all 727 shipments right | 9 |
| Running it | Monitoring alert at 45 minutes, dashboard, budget alert | 10 |

| What v1 achieved | Where it fell short |
|---|---|
| Live table about 4 seconds behind, far inside the 1-hour target | Kafka ran on one node in europe-west3-a: one zone failure stops everything |
| Reliability per carrier and lane: 3 of 4 lanes miss 75% | The stream dropped 86 schema v2 events; Spark kept them with a NULL carrier |
| Alert email about 9 minutes after the test event | €21.33 spent by 9 Dec, €17.07 of it the GKE cluster fee while at 0 nodes; about $250 to $320 a month if run 24/7 |
| Every event kept in a raw archive, so tables can be rebuilt | Built for one shipper only, in one project, with some IAM roles set by hand |

## 5. Why v2 looks the way it does

Each change in v2 comes from something I saw in my own project:

| What I saw in v1 | What v2 does about it |
|---|---|
| The GKE cluster fee cost €17.07 while it had 0 nodes, and the budget alert fired with a forecast warning | No clusters at all: about **$3.70 per shipper** a month at 25 shippers ([cost-estimate.md](docs/cost-estimate.md)) |
| Kafka ran on one node in europe-west3-a | Only regional or global managed services, and a dual-region archive ([ADR 007](docs/adr/007-staying-up-zone-and-region.md)) |
| The stream dropped **86 schema v2 events**; only my Databricks silver step got all 727 shipments right | One silver step in BigQuery maps v2 to v1 for every shipper, before anything else reads the data |
| HRZ carries most of Nordic Home's volume at 50 to 77% on time; NWL delivered 0 of 9 on KRPUS → USLGB | Predictions per carrier and lane, with a **trust flag** where last month's accuracy was below 70% ([ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md)) |
| My alert email came about 9 minutes after the test event | Alert kept at 45 minutes, below the 1-hour target; every alert links to a runbook ([ADR 008](docs/adr/008-environments-and-ci-cd.md)) |

The riskiest step of the move is replacing Kafka and Dataflow: old and new run side by side, counts are compared every hour against the archive, and rollback is pointing the ops view back ([migration plan](docs/redesign/migration-plan.md)).

## 6. Run v1 yourself

### Deploy it from scratch
In Cloud Shell, with Terraform 1.9.8 in `~/bin`. In every Terraform folder, copy `terraform.tfvars.example` to `terraform.tfvars`, fill in `project_id` and the other values in it, then run `terraform init && terraform apply`.

1. `gcloud config set project <project-id>` (Cloud Shell resets to "My First Project").
2. **Storage:** `sessions/01-.../starter` (raw bucket), then `sessions/02-.../starter` (BigQuery dataset `freight`) and `./load.sh` (bookings, rates, schedules).
3. **GKE:** `sessions/04-docker-and-kubernetes-on-gke/starter` (cluster `freight`, node pool, Artifact Registry). Then `$(terraform output -raw get_credentials)`. Build the generator image with `gcloud builds submit --tag europe-west3-docker.pkg.dev/<project-id>/freight/generator:v2 event-generator` (`docker push` fails from Cloud Shell).
4. **Kafka:** in `sessions/05-kafka-on-gke/starter`, run `./install-strimzi.sh`, then `kubectl apply -f kafka/kafka-cluster.yaml` and wait with `kubectl -n kafka wait kafka/freight --for=condition=Ready --timeout=600s`. Then apply `kafka/topic-ocean-events.yaml`, `kafka/client.yaml` and `kafka/producer.yaml`.
5. **Air events:** `sessions/06-pub-sub-and-app-engine/starter` (Pub/Sub topic and subscriptions, BigQuery subscription), then `gcloud app deploy --quiet` in `app/`.
6. **Speed layer:** `sessions/07-dataflow/starter`, then `kafka/open-kafka-to-vpc.sh`. In `pipeline/`, run `source ~/beam/bin/activate` and `./run-on-dataflow.sh`.
7. **Batch layer:** `sessions/08-spark-on-dataproc/starter`, then create the `freight-spark` cluster (`gcloud dataproc clusters create freight-spark --region europe-west3 --single-node ... --max-idle 30m`, full command in the session 8 workshop) and run `./run-batch.sh`.
8. **Monitoring and budget:** `sessions/10-production-readiness-and-project-lab/starter` (alert, dashboard, $45 budget). Fill in `alert_email` and `billing_account`.

**Not in Terraform yet:** the extra IAM roles I granted my own account in the console (container.admin, pubsub.admin, bigquery.admin, dataflow.admin, storage.admin, appengine.appCreator, Service Usage and Cloud Build roles), linking the billing account, the container images, the Kubernetes and Kafka objects (applied with `kubectl`), the App Engine deploy, and the Dataflow and Dataproc jobs (started by scripts). The images and jobs are runtime steps, not infrastructure. The IAM roles should move into Terraform next.

### Switch it off
1. Drain or cancel Dataflow: `gcloud dataflow jobs list --region europe-west3 --status=active`, then `gcloud dataflow jobs cancel <id> --region europe-west3` (cancel stops billing at once).
2. Delete the Dataproc cluster: `gcloud dataproc clusters delete freight-spark --region europe-west3 --quiet`.
3. Scale GKE to zero: `kubectl -n kafka delete pod kafka-client --ignore-not-found`, then in `sessions/04-.../starter` run `terraform apply -var node_count=0`. The cluster, disks and Kafka data stay. To wake it: `terraform apply`, then if the Kafka brokers don't come back, `kubectl -n kafka rollout restart deploy/strimzi-cluster-operator`.
4. Check that all three lists are empty: `gcloud dataflow jobs list --region europe-west3 --status=active; gcloud dataproc clusters list --region europe-west3; gcloud compute instances list`.

CI (`.github/workflows/ci.yml`) checks Terraform formatting and validation and the Python tests on every push and pull request.

### How we hear the platform has stopped being fresh

A Cloud Monitoring alert (Terraform in `sessions/10-production-readiness-and-project-lab/starter`) emails us when the oldest unread event in `air-events-dataflow` is older than **45 minutes**, below Nordic Home's 1-hour freshness target. Tested on 9 Dec 2026 with a 3-minute threshold: the email arrived about 9 minutes after the test event. What to do when it fires: [docs/runbooks/freshness-alert.md](docs/runbooks/freshness-alert.md). The budget alert was set at $45 per month in session 10 (Nordic Home's budget then; $90 since 11 Dec) and fired on 9 Dec with a forecast warning. Nordic Home ships by sea only, so a second alert on Dataflow `system_lag` is the next step.
