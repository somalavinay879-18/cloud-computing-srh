# Project report: a freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures, SRH Hamburg, winter 2026

Launch customer **SHP02 Nordic Home**: ocean only, 4 lanes (NLRTM → USHOU, DEHAM → USNYC, KRPUS → USLGB, SGSIN → BEANR). Targets: freshness **1 hour**, reliability **75% on time on every lane**, budget **$90 per month** (raised from $45 on 11 December 2026).

## 1. Architecture and why

Nordic Home plans store openings around container arrivals, so the platform has two jobs. It warns ops within an hour when a container is running late (**live**), and it measures carrier reliability per lane over weeks, so Nordic Home can choose carriers (**batch**). The data arrives in two shapes: shipment events one at a time, and schedules, bookings and rates as daily files. That's why I chose a **Lambda** architecture (ADR 001): a speed layer for events and a batch layer for files and history, both serving from BigQuery.

**What I built** in the workshops is the course's reference platform, in project `thematic-fort-515117-a6`. Ocean events go from a generator on GKE into **Kafka** (Strimzi, 3 brokers). Air events go from an **App Engine** webhook into **Pub/Sub**. A **Dataflow** streaming job reads both, drops broken messages, deduplicates on `event_id`, archives every raw message to **Cloud Storage** and writes `live_events` to **BigQuery**. A **Spark** job on **Dataproc** rebuilds the carrier reliability table from the archive. The same table can also be rebuilt by replaying Kafka through Dataflow (Kappa), and in **Databricks** as bronze, silver and gold Delta tables. Everything that can be is in Terraform, and CI on GitHub Actions checks it on every push.

**What I'd run for Nordic Home** is lighter (`docs/architecture/nordic-home.md`). Events go to Pub/Sub. A BigQuery subscription writes them to the live table within seconds, and a Cloud Storage subscription keeps the raw archive. An hourly BigQuery scheduled query builds the reliability table from `reliability.sql`. There's no Kafka, no Dataflow and no Dataproc cluster running all month. Building the full platform first was worth it: it gave me measured evidence (cost, freshness, failure modes) for each part I'm now leaving out.

## 2. Service choices and tradeoffs

| Choice | Chosen for Nordic Home | Rejected | Why |
|---|---|---|---|
| Processing pattern | Lambda with a light speed layer (ADR 001) | Kappa, batch only | Two data shapes. A 1-hour target needs no stream processor. Kappa needs Kafka and a streaming job running all month. The batch path kept the 86 schema v2 events that the stream dropped (`docs/lambda-vs-kappa.md`) |
| Event broker | Pub/Sub (ADR 002) | Kafka on GKE | Kafka was more robust (it survived a broker loss with no producer errors) and replays further back, but its node and cluster fee cost about $115 to $190 a month, against a $90 budget. Pub/Sub costs cents at this volume, and ordering keys give per-shipment order |
| Live path | Pub/Sub → BigQuery subscription | Dataflow streaming | Dataflow kept the live table about 4 seconds behind, but one worker costs about $120 a month. Seconds of freshness aren't needed for a 1-hour target |
| Batch path | BigQuery scheduled query | Spark on Dataproc, Databricks (ADR 003) | All three gave the same 18 carrier-day rows. Spark needs a cluster (about 4 minutes to create). Databricks is a second platform. BigQuery runs the same SQL with nothing to manage |
| Compute size | `e2-standard-4`, 1 node, scaled to 0 between sessions | Larger nodes, Autopilot | Enough for 3 Kafka brokers. The trial's 8-CPU quota meant the GKE node, the Dataproc cluster and a Dataflow job couldn't all run at once |
| Operations | CI on GitHub Actions, alert at 45 min, budget alert at $45 | Manual checks | Terraform formatting errors were caught in a pull request before merging, and an untested session 7 file was caught on the first run |

## 3. What I tried, what failed, what I changed

- **Billing and permissions:** billing wasn't linked yet in session 4, so I ran it on minikube and redid it on GKE once billing was linked. My account also needed extra admin roles for GKE, App Engine and Dataflow, which I granted in the console. These grants should move into Terraform.
- **Cloud Shell:** it resets to "My First Project", so every session starts with `gcloud config set project`. `docker push` failed, so I build images with `gcloud builds submit`. Long heredoc pastes got cut off, so I split them.
- **Kafka after scale-to-zero:** after waking the node, the Strimzi operator showed 3 ready brokers that didn't exist, and nothing restarted them until I restarted the operator. The node also gets a new IP each time, and a stale address made Dataflow time out on topic metadata. Fix: restart the operator, then refresh the `vpc` listener before launching Dataflow. This fragility is a main reason for ADR 002.
- **Schema drift:** in session 8 the partner feed's schema v2 events (`carrier_code`, `occurred_at`) produced an extra NULL row in the Spark table and were dropped by the stream. In Databricks I mapped v2 to v1 in silver, and the gold table counted all 727 shipments with the correct carrier and day.
- **Replay:** the first replay launch pointed at the old Kafka IP and never got going. Once I fixed the address it caught up with all 5,930 events in about a minute, after about 8 minutes of launch and worker start, then drained in 8 minutes.
- **CI:** the first CI design would have failed, because my finished `transforms.py` was only in `docs/`. I committed it to the pipeline folder, and all 13 tests pass. A deliberately broken Terraform file failed CI on a pull request, `terraform fmt` fixed it, and it was merged green.
- **Alert test:** with a 3-minute threshold and one test event, the alert email arrived about 9 minutes later. Cloud Monitoring reports with a few minutes' delay, so the threshold has to leave room for that.

## 4. Meeting the targets: freshness, reliability, budget

**Freshness (target 1 hour): met.** The Dataflow live table was about **4 seconds** behind (`docs/dataflow.md`). With a BigQuery subscription it's seconds as well. The reliability table is rebuilt hourly. An alert emails me when the oldest unread event is older than **45 minutes**, so I hear about a problem before the target is broken. Gap: that alert watches the air-events subscription. For ocean-only Nordic Home, the next step is an alert on the ocean path (the Pub/Sub subscription that replaces Kafka, or Dataflow `system_lag` while Dataflow runs).

**Reliability (target 75% on time on every lane): the platform measures it, and the carriers don't meet it.** In October, 3 of 4 lanes missed 75%: KRPUS → USLGB 45.7%, NLRTM → USHOU 63.2%, DEHAM → USNYC 63.3%. Only SGSIN → BEANR met it (100%). HRZ alone would meet the target on NLRTM → USHOU (77.3%). NWL delivered 0 of 9 shipments on time on KRPUS → USLGB, but all 5 on time on DEHAM → USNYC (`docs/metrics.md`). A simple model that knows the carrier predicted delays with 0.676 accuracy, against 0.569 for always guessing "on time". The lane alone did worse than guessing. So the platform's answer for Nordic Home is to route lanes to the carriers that meet 75% (`docs/week-3.md`).

**Budget (target $90 per month, $45 until 11 December): the workshop platform misses it, and my design meets it.** Real spend from 16 November to 9 December was **€21.33** without credits (Kubernetes Engine €17.07, Compute Engine €2.18, networking €1.77, Dataflow €0.21), with everything off between sessions. The budget alert, set at $45 in session 10, already forecasts that December will pass it. Running 24/7, the workshop platform would cost about **$320 per month** with no free tier, mostly the GKE node for Kafka and the Dataflow worker (`docs/cost-estimate.md`). The design in section 1 drops both. Pub/Sub, its BigQuery and Cloud Storage subscriptions and hourly scheduled queries come to **under $10 per month**. Nordic Home gives up seconds-level freshness (they need 1 hour) and Kafka's 30-day replay (the Cloud Storage archive replaces it).

## 5. The redesign

The evolution brief turns my platform into a product for **25 shippers**, with about four times today's events. Nordic Home's launch budget is $90, and the brief allows half of it, $45, as the average per shipper ($1,125 a month for 25), and it adds two requirements: a predicted arrival date every morning for each open container, and a quarterly carrier scorecard that never changes once sent. Every requirement, its priority and the trade-offs are in `docs/redesign/impact.md`; the new diagram is in `docs/architecture/v2.md`.

**What I kept:** Pub/Sub, BigQuery, the Cloud Storage raw archive and `reliability.sql` with the schema v2 fix. **What I removed:** Kafka, GKE, Dataflow and Dataproc. They are always-on or zonal: my own bill showed €17.07 of €21.33 was the GKE cluster fee while it had 0 nodes, and Kafka ran in one zone, which can't meet 99.5% availability.

**The main changes, each with an ADR:**
- **One shipper never sees another (ADR 004):** shared tables clustered by `shipper_id`, used only internally; each shipper gets its own dataset of views. The archive has one folder per shipper, so deleting a shipper within 30 days is one script. Rejected: one project per shipper (25 copies of everything) and row-level security alone (one wrong policy leaks everything).
- **Predicted arrival (ADR 005):** a BigQuery ML model of arrival delay from carrier, lane, vessel and departure delay, run at 06:00, with last month's accuracy per lane and carrier and a trust flag below 70%. On a lane where it doesn't beat the simple baseline (planned arrival plus the lane's average delay), the baseline is shown. My session 9 model already showed the carrier carries the signal (0.676 against 0.569 for always guessing "on time").
- **Scorecard (ADR 006):** computed as of a cutoff time, stored append-only, and the sent file kept with object retention, so any past scorecard can be produced again.
- **Staying up (ADR 007):** regional managed services survive a zone; a dual-region archive loses at most about 20 minutes of data in a region loss, with about 4 hours to rebuild. A hot standby (about $160 in total, inside $1,125) is an option the company can switch on, not a default.
- **A bigger team (ADR 008):** dev, staging and prod projects, Terraform state in Cloud Storage, and plan and apply only through CI.
- **Shipper API, later (ADR 009):** a small read-only API on Cloud Run behind API Gateway, with a key and a quota per shipper, reading only that shipper's views. It comes after isolation is proven, because it is the only part that faces the internet.
- **Benchmark:** shown only on lanes with at least 5 shippers and none above 40% of the shipments, so no shipper can work out another's numbers.

**Cost:** about **$93 a month for all 25, or $3.70 per shipper**, against $45, and about **$79** with the API scaling to zero, under $90 even as a total (`docs/cost-estimate.md`), at list price with nothing free. At 10× the volume the first thing to run out is the BigQuery bill, not throughput, and an incremental gold rebuild keeps it inside budget (`docs/what-if.md`). The 26th shipper adds about $1.70. **Migration** (`docs/redesign/migration-plan.md`): six phases, with old and new running side by side and counts compared per shipper and day. The riskiest step is moving from Kafka and Dataflow to Pub/Sub and BigQuery, because it touches every event: a one-week dual write, then two weeks side by side with hourly counts checked against the archive. Rollback is pointing the ops view back at the old tables.
