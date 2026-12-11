# Freight platform for SHP02 Nordic Home (Vinay Somala)

My fork of the course repo. My launch customer is **SHP02 Nordic Home**, a furniture chain that plans new store openings around container arrivals. A late ship means an empty showroom on opening day.

| Target | Value | Where I measured it |
|---|---|---|
| Freshness | 1 hour | Live table about 4 seconds behind (`docs/dataflow.md`). The alert fires at 45 minutes (see the end of this README) |
| Reliability | 75% on time on every lane | 3 of 4 lanes miss it, driven by carriers HRZ, KST, NWL and ORS (`docs/metrics.md`). Per carrier and day in `docs/lambda-vs-kappa.md` |
| Budget | $90 per month (raised from $45 on 11 Dec) | Spent €21.33 so far. About $250 to $320 a month if the workshop platform ran 24/7, so I designed a lighter one (`docs/cost-estimate.md`) |

## Version 1: what I built in the workshops (sessions 1 to 10)

The reference platform from session 3, built step by step in my own project `thematic-fort-515117-a6` for one customer, Nordic Home. It is a **Lambda architecture**: shipment events stream through a **speed layer** because ops must see containers at risk within the hour, and carrier files arrive daily, so a **batch layer** rebuilds the carrier reliability table.

| Layer | What I built | Session |
|---|---|---|
| Batch: storage | Raw bucket in Cloud Storage, BigQuery dataset `freight`, bookings, rates and schedules loaded | 1 to 2 |
| Speed: ocean events | Event generator on GKE, Kafka (Strimzi) on GKE, topic `ocean-events` | 4 to 5 |
| Speed: air events | App Engine webhook into Pub/Sub `air-events` | 6 |
| Speed: processing | Dataflow streaming job: parse, deduplicate, window, write to BigQuery `live_events` and a raw copy to Cloud Storage | 7 |
| Batch: rebuild | Dataproc Spark rebuilds `carrier_reliability_batch` from the archive | 8 |
| Batch: cleaning | Databricks silver step, the only one that got all 727 shipments right | 9 |
| Running it | Monitoring alert at 45 minutes, dashboard, $45 budget | 10 |

| What v1 achieved | Where it fell short |
|---|---|
| Live table about 4 seconds behind, far inside the 1-hour target | Kafka ran on one node in europe-west3-a: one zone failure stops everything |
| Reliability per carrier and lane: 3 of 4 lanes miss 75% | The stream dropped 86 schema v2 events; Spark kept them with a NULL carrier |
| Alert email about 9 minutes after the test event | €21.33 spent by 9 Dec, mostly the GKE cluster fee while at 0 nodes; about $250 to $320 a month if run 24/7 |
| Every event kept in a raw archive, so tables can be rebuilt | Built for one shipper only, in one project, with some IAM roles set by hand |

![Version 1 architecture](architecture/v1.png)

**Built:** Kafka on GKE, Pub/Sub, App Engine, Dataflow, Cloud Storage, Dataproc, BigQuery, Databricks, Monitoring. **Weak spots:** always-on clusters, single zone, one shipper, no dev/staging/prod.

| Decision | Where |
|---|---|
| Lambda with a light speed layer | [ADR 001](docs/adr/001-processing-pattern.md) |
| Pub/Sub, not Kafka, for Nordic Home | [ADR 002](docs/adr/002-pubsub-not-kafka.md) |
| BigQuery, not Databricks | [ADR 003](docs/adr/003-bigquery-not-databricks.md) |
| Lambda vs Kappa comparison | [docs/lambda-vs-kappa.md](docs/lambda-vs-kappa.md) |
| Design I'd run for Nordic Home only | [docs/architecture/nordic-home.md](docs/architecture/nordic-home.md) |
| 10× the volume, and 30% over budget | [docs/what-if.md](docs/what-if.md) |

## Version 2: what I'd build for 25 shippers (evolution brief, Dec 2026)

The company now sells this platform to 25 shippers. Nordic Home stays my launch customer, with two new asks: **a predicted arrival date every morning for each open container**, and **a quarterly carrier scorecard that never changes once sent**. My redesign is shaped by what went wrong or cost too much in my own workshops:

| What I saw in my own project | What v2 does about it |
|---|---|
| €21.33 spent by 9 Dec, mostly the GKE cluster fee (€17.07) while it sat at 0 nodes; the $45 budget alert fired with a forecast warning | No clusters at all. Pub/Sub, BigQuery and Cloud Run only: about **$3.70 per shipper** a month at 25 shippers (`docs/cost-estimate.md`) |
| Kafka ran on one node in europe-west3-a: one zone failure would stop everything | Only regional or global managed services; dual-region raw archive (ADR 007) |
| The stream dropped **86 schema v2 events**; Spark kept them with a NULL carrier. Only my Databricks silver step got all 727 shipments right | One silver step in BigQuery maps v2 to v1 for every shipper, before anything else reads the data |
| HRZ carries most of Nordic Home's volume and is at 50 to 77% on time; NWL delivered 0 of 9 on KRPUS → USLGB | Predictions per carrier and lane, with a **trust flag** where last month's accuracy was below 70% (ADR 005) |
| My alert email came about 9 minutes after the test event | Kept at 45 minutes, below the 1-hour target; every alert now links to a runbook (ADR 008) |

![Version 2 architecture](docs/architecture/v2.png)

**Removed:** Kafka, GKE, Dataflow, Dataproc. **Added:** archive per shipper, views per shipper, benchmark, predictions, scorecard, API, dev/staging/prod.

| Decision | Where |
|---|---|
| How 25 shippers share tables but never see each other, and how one is deleted | [ADR 004](docs/adr/004-multi-tenancy-and-deletion.md) |
| Predicted arrival with BigQuery ML | [ADR 005](docs/adr/005-predicted-arrival-bigquery-ml.md) |
| Scorecard that never changes | [ADR 006](docs/adr/006-immutable-quarterly-scorecard.md) |
| Zone and region failures | [ADR 007](docs/adr/007-staying-up-zone-and-region.md) |
| Environments and CI/CD | [ADR 008](docs/adr/008-environments-and-ci-cd.md) |
| Every requirement, priority and trade-off | [docs/redesign/impact.md](docs/redesign/impact.md) |
| Detailed v2 diagram | [docs/architecture/v2.md](docs/architecture/v2.md) |
| How I'd move there without losing data | [docs/redesign/migration-plan.md](docs/redesign/migration-plan.md) |

The rest of this README describes the platform **as it runs today** (version 1).

## What the platform does for Nordic Home
- **Ops view (live):** every shipment event (booked, loaded, departed, delayed, arrived) lands in BigQuery within seconds, so ops sees containers at risk well inside 1 hour.
- **Exec view (batch):** a **carrier reliability table** per carrier and arrival day (`reliability.sql`), and delay per lane, so Nordic Home can choose carriers that meet 75% on time.

## Architecture today (v1): what I built, and what I'd run for Nordic Home
- **Design for Nordic Home:** `docs/architecture/nordic-home.md`. Pub/Sub → BigQuery for live events, a raw archive in Cloud Storage, and scheduled SQL in BigQuery for the reliability table. No always-on clusters.
- **Decisions:** `docs/adr/001-processing-pattern.md` (Lambda with a light speed layer), `docs/adr/002-pubsub-not-kafka.md`, `docs/adr/003-bigquery-not-databricks.md`. The comparison behind them: `docs/lambda-vs-kappa.md`, `docs/week-3.md`.
- **What I built in the workshops** (the reference platform, all running in project `thematic-fort-515117-a6`):

```mermaid
flowchart LR
  gen["Event generator<br/>(GKE pod)"] --> kafka["Kafka on GKE<br/>ocean-events"]
  hook["App Engine webhook"] --> ps["Pub/Sub<br/>air-events"]
  kafka --> df["Dataflow<br/>parse, dedupe, window"]
  ps --> df
  df --> live["BigQuery<br/>live_events"]
  df --> raw["Cloud Storage<br/>raw archive"]
  raw --> spark["Dataproc Spark<br/>batch rebuild"]
  spark --> rel["BigQuery<br/>carrier_reliability_batch"]
  live --> ops["Ops view"]
  rel --> exec["Exec view"]
```

## Deploy it from scratch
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

## Switch it off
1. Drain or cancel Dataflow: `gcloud dataflow jobs list --region europe-west3 --status=active`, then `gcloud dataflow jobs cancel <id> --region europe-west3` (cancel stops billing at once).
2. Delete the Dataproc cluster: `gcloud dataproc clusters delete freight-spark --region europe-west3 --quiet`.
3. Scale GKE to zero: `kubectl -n kafka delete pod kafka-client --ignore-not-found`, then in `sessions/04-.../starter` run `terraform apply -var node_count=0`. The cluster, disks and Kafka data stay. To wake it: `terraform apply`, then if the Kafka brokers don't come back, `kubectl -n kafka rollout restart deploy/strimzi-cluster-operator`.
4. Check that all three lists are empty: `gcloud dataflow jobs list --region europe-west3 --status=active; gcloud dataproc clusters list --region europe-west3; gcloud compute instances list`.

CI (`.github/workflows/ci.yml`) checks Terraform formatting and validation and the Python tests on every push and pull request.

Course: [sham100768/cloud-computing-srh](https://github.com/sham100768/cloud-computing-srh) (Cloud Computing and Data Architectures, SRH Hamburg, winter 2026).

## How we hear the platform has stopped being fresh

A Cloud Monitoring alert (Terraform in `sessions/10-production-readiness-and-project-lab/starter`) emails us when the oldest unread event in `air-events-dataflow` is older than **45 minutes**, below the 1-hour freshness target of Nordic Home. It was tested on 9 Dec 2026 with a 3-minute threshold: the email arrived about 9 minutes after the test event. The budget alert, set at $45 per month in session 10 (Nordic Home's budget then; it is $90 since 11 Dec), also fired on 9 Dec with a forecast warning. Nordic Home ships ocean only, so a second alert on Dataflow `system_lag` is the next step.
