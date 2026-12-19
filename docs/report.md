# Project report: a freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures, SRH Hamburg, winter 2026

Launch customer **SHP02 Nordic Home**: ocean only, 4 lanes (NLRTM → USHOU, DEHAM → USNYC, KRPUS → USLGB, SGSIN → BEANR). Targets: freshness **1 hour**, reliability **75% on time on every lane**, budget **$90 per month** (raised from $45 on 11 December 2026).

## 1. Architecture and why

Nordic Home plans store openings around container arrivals, so the platform has two jobs. It warns ops within an hour when a container is running late (**live**), and it measures carrier reliability per lane over weeks, so Nordic Home can choose carriers (**batch**). The data arrives in two shapes: shipment events one at a time, and schedules, bookings and rates as daily files. That's why I chose a **Lambda** architecture (ADR 001): a speed layer for events and a batch layer for files and history, both serving from BigQuery.

**What I built** in the workshops is the course's reference platform, in project `thematic-fort-515117-a6`. Ocean events go from a generator on GKE into **Kafka** (Strimzi, 3 brokers). Air events go from an **App Engine** webhook into **Pub/Sub**. A **Dataflow** streaming job reads both, drops broken messages, deduplicates on `event_id`, archives every raw message to **Cloud Storage** and writes `live_events` to **BigQuery**. A **Spark** job on **Dataproc** rebuilds the carrier reliability table from the archive. The same table can also be rebuilt by replaying Kafka through Dataflow (Kappa), and in **Databricks** as bronze, silver and gold Delta tables. Everything that can be is in Terraform, and CI on GitHub Actions checks it on every push.

![v1: what I built in the workshops](../architecture/v1-built.png)

*v1 as built. Red dashed parts are what I'd remove; the line under the frame is the cost of each part if it ran 24/7.*

**What I'd run for Nordic Home** is lighter (`docs/architecture/nordic-home.md`). Events go to Pub/Sub. A BigQuery subscription writes them to the live table within seconds, and a Cloud Storage subscription keeps the raw archive. An hourly BigQuery scheduled query builds the reliability table from `reliability.sql`. There's no Kafka, no Dataflow and no Dataproc cluster running all month. Building the full platform first was worth it: it gave me measured evidence (cost, freshness, failure modes) for each part I'm now leaving out.

## 2. Service choices and trade-offs

My three biggest choices, each tied to Nordic Home's 1-hour freshness and $90 budget:

| Choice | Picked | Rejected | Why |
|---|---|---|---|
| Event broker ([ADR 002](adr/002-pubsub-not-kafka.md)) | Pub/Sub | Kafka on GKE | Kafka was more robust (it survived a broker loss with no producer errors) and replays further back, but its node and cluster fee cost about $115 to $190 a month, against a $90 budget, and it ran in one zone. Pub/Sub costs cents at this volume, and ordering keys keep per-shipment order |
| Streaming or hourly ([ADR 001](adr/001-processing-pattern.md)) | A BigQuery subscription for raw events, hourly SQL for the tables | Dataflow streaming | Dataflow kept the live table about 4 seconds behind, but one worker costs about $120 a month. Nordic Home needs 1 hour, not seconds. The hourly batch path also kept the 86 schema v2 events the stream dropped ([lambda-vs-kappa.md](lambda-vs-kappa.md)) |
| Where the batch runs ([ADR 003](adr/003-bigquery-not-databricks.md)) | BigQuery scheduled queries | Spark on Dataproc, Databricks | All three gave the same 18 carrier-day rows. Spark needs a cluster (about 4 minutes to create, and the 8-vCPU quota stopped it running next to GKE and Dataflow). Databricks is a second platform and a second bill. BigQuery runs the same SQL with nothing to manage |

## 3. What I tried, what failed, what I changed

**1. Kafka broke after scaling to zero.** *What I saw:* after waking the GKE node, the Strimzi operator showed 3 ready brokers that didn't exist, Dataflow timed out on topic metadata, and my first replay never got going. *The cause:* nothing restarted the brokers until I restarted the operator, and the node came back with a new IP while the `vpc` listener still had the old one. *What I changed:* I restart the operator and refresh the listener before launching Dataflow. The replay then caught up with all 5,930 events in about a minute. This fragility is a main reason I chose Pub/Sub ([ADR 002](adr/002-pubsub-not-kafka.md)).

**2. The stream dropped 86 events.** *What I saw:* in session 8 the Spark table had an extra NULL row, and the streaming table was missing events. *The cause:* the partner feed's schema v2 renamed two fields (`carrier` to `carrier_code`, `event_time` to `occurred_at`), and both pipelines only knew v1. *What I changed:* in Databricks I mapped v2 to v1 in silver with `COALESCE`, and the gold table counted all 727 shipments with the right carrier and day. The same mapping is in my v2 silver step and in the clean view in [`platform/`](../platform).

**3. The freshness alert took 9 minutes.** *What I saw:* with a 3-minute threshold and one test event, the email arrived about 9 minutes later. *The cause:* Cloud Monitoring reports metrics with a few minutes' delay. *What I changed:* the threshold is 45 minutes, so the alert fires with 15 minutes left before the 1-hour target is broken. The alert watched the air path, so I wrote two ocean-path alerts for Nordic Home in [`platform/`](../platform).

Smaller problems: billing wasn't linked in session 4, so I ran it on minikube first and redid it on GKE; `docker push` failed in Cloud Shell, so I build with `gcloud builds submit`; and CI caught a broken Terraform file and an untested `transforms.py` before they reached `main`. Deploying my own design on 19 December found two more: the clean view kept 0 rows because it compared `mode` with `'ocean'` while events say `OCEAN` (fixed with `UPPER`), and the first apply failed because a bucket permission took a minute to take effect.

## 4. Meeting the targets: freshness, reliability, budget

| Target | Measured | How I measured it | Result, and what I'd change |
|---|---|---|---|
| Freshness: under 1 hour | Workshop platform: about **4 seconds** behind. My design (`platform/`): **worst of 15 checks under 1 second** against a 1-hour target (the worst check is above p95). The clean view is a view, so it is just as fresh | Newest event against the current time: 3,727 rows in `live_events` ([dataflow.md](dataflow.md)); for my design, 760 events over 6 minutes on 19 December ([platform-test.md](platform-test.md)); alert test: email about 9 minutes after a test event | **Met by both.** The alert fires at 45 minutes. My design's clean view also removed all 34 duplicates (726 events) |
| Reliability: 75% on time on every lane | **1 of 4 lanes**: SGSIN → BEANR 100%, DEHAM → USNYC 63.3%, NLRTM → USHOU 63.2%, KRPUS → USLGB 45.7% | `reliability.sql` over October shipments ([metrics.md](metrics.md)) | **Missed on 3 lanes, by 11.7 to 29.3 points, because of the carriers.** NWL delivered 0 of 9 on time on KRPUS → USLGB. Fix: route lanes to carriers that meet 75% (HRZ: 77.3% on NLRTM → USHOU), and give planners a predicted arrival (section 5) |
| Budget: $90 a month | **€21.33** spent 16 Nov to 9 Dec; about **$320** a month if run 24/7 | Billing report without credits; list prices for europe-west3 ([cost-estimate.md](cost-estimate.md)) | **The workshop platform misses it by about $230.** €17.07 of my bill was the GKE cluster fee with 0 nodes. My lighter design (section 1) comes to **under $10** |

The reliability miss is the platform working: it shows Nordic Home which carriers fail. A simple model that knows the carrier predicted delays with 0.676 accuracy, against 0.569 for always guessing "on time", so the carrier carries the signal.

## 5. The redesign

The evolution brief turns my platform into a product for **25 shippers**, with about four times today's events. Nordic Home's launch budget is $90, and the brief allows half of it, $45, as the average per shipper ($1,125 a month for 25), and it adds two requirements: a predicted arrival date every morning for each open container, and a quarterly carrier scorecard that never changes once sent. Every requirement, its priority and the trade-offs are in `docs/redesign/impact.md`; the new diagram is in `docs/architecture/v2.md`.

![v2: proposed for 25 shippers](architecture/v2-proposed.png)

*v2. Orange parts are new, the dashed API comes later, and the line under the frame breaks the $173 down by part.*

**What I kept:** Pub/Sub, BigQuery, the Cloud Storage raw archive and `reliability.sql` with the schema v2 fix. **What I removed:** Kafka, GKE, Dataflow and Dataproc. They are always-on or zonal: my own bill showed €17.07 of €21.33 was the GKE cluster fee while it had 0 nodes, and Kafka ran in one zone, which can't meet 99.5% availability.

**The main changes, each with an ADR:**

- **One shipper never sees another (ADR 004):** shared tables clustered by `shipper_id`, used only internally; each shipper gets its own dataset of views. The archive has one folder per shipper, so deleting a shipper within 30 days is one script. Rejected: one project per shipper (25 copies of everything) and row-level security alone (one wrong policy leaks everything).
- **Predicted arrival (ADR 005):** a BigQuery ML model of arrival delay from carrier, lane, vessel and departure delay, run at 06:00, with last month's accuracy per lane and carrier and a trust flag below 70%. On a lane where it doesn't beat the simple baseline (planned arrival plus the lane's average delay), the baseline is shown. My session 9 model already showed the carrier carries the signal (0.676 against 0.569 for always guessing "on time").
- **Scorecard (ADR 006):** computed as of a cutoff time, stored append-only, and the sent file kept with object retention, so any past scorecard can be produced again.
- **Staying up (ADR 007):** regional managed services survive a zone, and a warm standby in a 2nd region (a second BigQuery subscription and the same hourly rebuild) lets the ops view switch over in minutes after a region loss. The dual-region archive stays as the source for any rebuild.
- **A bigger team (ADR 008):** dev, staging and prod projects, Terraform state in Cloud Storage, and plan and apply only through CI.
- **Shipper API, later (ADR 009):** a small read-only API on Cloud Run behind API Gateway, with a key and a quota per shipper, reading only that shipper's views. It comes after isolation is proven, because it is the only part that faces the internet.
- **Benchmark:** shown only on lanes with at least 5 shippers and none above 40% of the shipments, so no shipper can work out another's numbers.

**Cost:** about **$173 a month for all 25, or $6.90 per shipper**, against a budget of $45 per shipper ($1,125 for 25), at list price with nothing free and with a 20% buffer (`docs/cost-estimate.md`). At 10× the volume the first thing to run out is the BigQuery bill, not throughput, and an incremental gold rebuild keeps it inside budget (`docs/what-if.md`). The 26th shipper adds about $3.40. **Migration** (`docs/redesign/migration-plan.md`): six phases, with old and new running side by side and counts compared per shipper and day. The riskiest step is moving from Kafka and Dataflow to Pub/Sub and BigQuery, because it touches every event: a one-week dual write, then two weeks side by side with hourly counts checked against the archive. Rollback is pointing the ops view back at the old tables.

**What I changed after the board.** The board said my estimate of $79 to $93 was too cheap to be believable: about 7% of the budget for a product sold to 25 shippers. I checked it line by line and changed three things. First, a **warm standby in a 2nd region** (about $40 a month): before, a region loss meant about 4 hours of rebuilding, more than the 3.6 hours a month that 99.5% allows, so the target did not hold. Now the ops view switches over in minutes (ADR 007). Second, I added **costs I had left out**: CI minutes for a private repo, Secret Manager, Artifact Registry, Cloud Scheduler and the Terraform state bucket (about $13). Third, a **20% buffer** for growth and query mistakes, because BigQuery queries are my least certain line. The API keeps one warm instance, so shippers' first calls are fast. The total is now **about $173 a month, $6.90 per shipper, about 15% of the budget**. Finally, I **deployed my design and measured it** rather than only estimating: under 1 second behind, duplicates removed, archive written ([platform-test.md](platform-test.md)). I still don't buy Dataflow streaming or Kafka: the target is 1 hour, so they would add cost without meeting a requirement.
