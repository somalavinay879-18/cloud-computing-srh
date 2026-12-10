# Freight platform for SHP02 Nordic Home (Vinay Somala)

My fork of the course repo. My launch customer is **SHP02 Nordic Home**, a furniture chain that plans new store openings around container arrivals. A late ship means an empty showroom on opening day.

| Target | Value | Where I measured it |
|---|---|---|
| Freshness | 1 hour | Live table about 4 seconds behind (`docs/dataflow.md`). The alert fires at 45 minutes (see the end of this README) |
| Reliability | 75% on time on every lane | 3 of 4 lanes miss it, driven by carriers HRZ, KST, NWL and ORS (`docs/metrics.md`). Per carrier and day in `docs/lambda-vs-kappa.md` |
| Budget | $45 per month | Spent €21.33 so far. About $250 to $320 a month if the workshop platform ran 24/7, so I designed a lighter one (`docs/cost-estimate.md`) |

## Version 2: what I'd build for 25 shippers (evolution brief, Dec 2026)

The company now sells this platform to 25 shippers. Nordic Home stays my launch customer, with two new asks: **a predicted arrival date every morning for each open container**, and **a quarterly carrier scorecard that never changes once sent**. My redesign is shaped by what went wrong or cost too much in my own workshops:

| What I saw in my own project | What v2 does about it |
|---|---|
| €21.33 spent by 9 Dec, mostly the GKE cluster fee (€17.07) while it sat at 0 nodes; the $45 budget alert fired with a forecast warning | No clusters at all. Pub/Sub, BigQuery and Cloud Run only: about **$3.70 per shipper** a month at 25 shippers (`docs/cost-estimate.md`) |
| Kafka ran on one node in europe-west3-a: one zone failure would stop everything | Only regional or global managed services; dual-region raw archive (ADR 007) |
| The stream dropped **86 schema v2 events**; Spark kept them with a NULL carrier. Only my Databricks silver step got all 727 shipments right | One silver step in BigQuery maps v2 to v1 for every shipper, before anything else reads the data |
| HRZ carries most of Nordic Home's volume and is at 50 to 77% on time; NWL delivered 0 of 9 on KRPUS → USLGB | Predictions per carrier and lane, with a **trust flag** where last month's accuracy was below 70% (ADR 005) |
| My alert email came about 9 minutes after the test event | Kept at 45 minutes, below the 1-hour target; every alert now links to a runbook (ADR 008) |

```mermaid
flowchart TB
  subgraph in["1 · Events in (25 shippers, every event has shipper_id)"]
    feeds["Carrier feeds + daily files"] --> ps["Pub/Sub"]
  end
  subgraph keep["2 · Keep everything"]
    ps --> arch["Raw archive, dual-region<br/>one folder per shipper<br/>(delete a shipper = delete its folder)"]
    ps --> bronze["BigQuery bronze"]
  end
  subgraph clean["3 · Clean once, for everyone"]
    bronze --> silver["Silver: schema v2 → v1, dedupe"]
    arch -. rebuild .-> silver
    silver --> gold["Gold: on-time per carrier, lane, day"]
  end
  subgraph nh["4 · New for Nordic Home"]
    gold --> pred["06:00 predicted arrival<br/>+ last month's accuracy"]
    gold --> card["Quarterly scorecard<br/>frozen at a cutoff"]
  end
  subgraph out["5 · Each shipper sees only its own"]
    gold --> v["Own dataset of views per shipper"]
    pred --> v
    card --> v
    bench["Market benchmark<br/>only lanes with 5+ shippers"] --> v
    gold --> bench
    v --> ops["Ops view"]
    v --> api["API, quota per shipper"]
  end
```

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

## Architecture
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

---

# Cloud Computing and Data Architectures — SRH Hamburg, Winter 2026

Over five weeks you build a freight-analytics data platform on Google Cloud, layer by layer, then redesign it and defend it at an architecture board.

Sessions run 16:30–19:00 in seminar room 1.4.

## Start here
1. Read the [course overview](COURSE_OVERVIEW.md)
2. [Set up Google Cloud](setup/gcp.md)
3. [Set up Databricks Free Edition](setup/databricks.md)
4. Fork this repo in session 3: your fork holds your own project, and it's what you hand in.

## Schedule
| # | Date | Session |
|---|---|---|
| 01 | 2026-11-16 | [Cloud architecture and GCP fundamentals](sessions/01-cloud-architecture-and-gcp-fundamentals) |
| 02 | 2026-11-18 | [Storing data in the cloud](sessions/02-storing-data-in-the-cloud) |
| 03 | 2026-11-20 | [Batch, streams and architecture patterns](sessions/03-batch-streams-and-architecture-patterns) |
| 04 | 2026-11-23 | [Docker and Kubernetes on GKE](sessions/04-docker-and-kubernetes-on-gke) |
| 05 | 2026-11-25 | [Kafka on GKE](sessions/05-kafka-on-gke) |
| 06 | 2026-11-30 | [Pub/Sub and App Engine](sessions/06-pub-sub-and-app-engine) |
| 07 | 2026-12-02 | [Dataflow](sessions/07-dataflow) |
| 08 | 2026-12-03 | [Spark on Dataproc](sessions/08-spark-on-dataproc) |
| 09 | 2026-12-04 | [Databricks](sessions/09-databricks) |
| 10 | 2026-12-09 | [Production readiness and project lab](sessions/10-production-readiness-and-project-lab) |
| 11 | 2026-12-10 | [Evolution brief](sessions/11-evolution-brief) |
| 12 | 2026-12-11 | [Redesign lab](sessions/12-redesign-lab) |
| 13 | 2026-12-14 | [Architecture board: shippers 1-3](sessions/13-architecture-board-shippers-1-3) |
| 14 | 2026-12-16 | [Architecture board: shippers 4-6](sessions/14-architecture-board-shippers-4-6) |
| 15 | 2026-12-18 | [Architecture board: shipper 7, then recap and AI foundations](sessions/15-recap-and-ai-foundations) |

## Repo layout
- `setup/` — account setup guides
- `sessions/` — one folder per session: slides, workshop, starter code, notes
- `project/` — brief, report template, marking criteria
- `architecture/` — reference architecture
- `event-generator/` — the shipment event generator used from session 2

## How we hear the platform has stopped being fresh

A Cloud Monitoring alert (Terraform in `sessions/10-production-readiness-and-project-lab/starter`) emails us when the oldest unread event in `air-events-dataflow` is older than **45 minutes**, below the 1-hour freshness target of Nordic Home. It was tested on 9 Dec 2026 with a 3-minute threshold: the email arrived about 9 minutes after the test event. The budget alert for $45 per month also fired on 9 Dec with a forecast warning. Nordic Home ships ocean only, so a second alert on Dataflow `system_lag` is the next step.
