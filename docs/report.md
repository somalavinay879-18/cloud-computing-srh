# Project report: a freight platform for SHP02 Nordic Home

Vinay Somala · Cloud Computing and Data Architectures, SRH Hamburg, winter 2026

| Launch customer | Lanes (ocean only) | Freshness | Reliability | Budget |
|----------|--------------------|------|----------|------------|
| SHP02 Nordic Home | NLRTM → USHOU, DEHAM → USNYC, KRPUS → USLGB, SGSIN → BEANR | 1 hour | 75% on time, every lane | $90 a month (was $45 until 11 Dec) |

**Summary.** I built the full course platform and measured it: about 4 seconds behind against a 1-hour target, 1 of 4 lanes at 75% on time, and about $320 a month if run 24/7 against a $90 budget. Nordic Home needs neither streaming nor Kafka, so I designed and deployed a lighter platform on Pub/Sub and BigQuery: under 1 second behind, estimated under $10 a month. The redesign for 25 shippers costs about $173 a month, $6.90 per shipper against $45.

## 1. Architecture and why

Nordic Home plans store openings around container arrivals, so the platform has two jobs: warn the ops team within an hour when a container runs late, and show over weeks which carriers are reliable on which lane. The data also comes in two shapes: shipment events one by one, and schedules, bookings and rates as daily files. So I chose a Lambda architecture (ADR 001): a speed layer for events, a batch layer for files and history, and BigQuery as the one place where both are read.

In the workshops I built the full course platform (project `thematic-fort-515117-a6`). Ocean events went from a generator on GKE into Kafka, air events from an App Engine webhook into Pub/Sub. A Dataflow streaming job read both, removed broken messages and duplicates, archived every raw message in Cloud Storage and wrote `live_events` in BigQuery. Spark on Dataproc rebuilt the reliability table from the archive; I also rebuilt it by replaying Kafka and in Databricks. Nordic Home sees the results in an **ops view** of containers at risk and an **exec view** of on-time rates per lane, both reading BigQuery. Everything is in Terraform and checked by CI on every push.

![v1: what I built in the workshops](architecture/report-v1.png)

*Figure 1. v1 as I built it. Red dashed parts are removed in my design. Full-size version with costs per part: [`architecture/v1-built.png`](../architecture/v1-built.png).*

For Nordic Home alone I would run a lighter design (`docs/architecture/nordic-home.md`): Pub/Sub, a BigQuery subscription into the live table, a Cloud Storage subscription for the archive, and an hourly scheduled query with `reliability.sql`. Nothing runs all month. Building the full version first was still useful: it gave me measured cost, freshness and failures for every part I now leave out.

## 2. Service choices and trade-offs

My three biggest decisions, each driven by the 1-hour target and the $90 budget:

| Decision | I picked | I rejected | Why |
|--------|--------|-------|------------------------|
| Event broker ([ADR 002](adr/002-pubsub-not-kafka.md)) | Pub/Sub | Kafka on GKE | Kafka survived a broker loss with no producer errors and replays further back, but costs about $115 to $190 a month and ran in one zone. Pub/Sub costs cents at this volume; ordering keys keep each shipment's events in order |
| Streaming or hourly ([ADR 001](adr/001-processing-pattern.md)) | BigQuery subscription, hourly SQL | Dataflow streaming | Dataflow was about 4 s behind, but one worker costs about $120 a month for seconds Nordic Home doesn't need. The hourly path also kept the 86 schema v2 events the stream dropped ([lambda-vs-kappa.md](lambda-vs-kappa.md)) |
| Where the batch runs ([ADR 003](adr/003-bigquery-not-databricks.md)) | BigQuery scheduled queries | Spark on Dataproc, Databricks | All three gave the same 18 carrier-day rows. Spark needs a cluster (4 minutes to start, and the 8-vCPU quota blocked it next to GKE); Databricks is a second platform and bill |

## 3. What I tried, what failed, what I changed

**Kafka broke after scaling to zero.** *Saw:* after I scaled the GKE node back up, Dataflow timed out on topic metadata and my replay never started. *Found:* the Strimzi operator reported 3 ready brokers that were not running, and the node's new IP no longer matched the address the `vpc` listener advertised. *Changed:* I restart the operator and refresh the listener before starting Dataflow; the replay then caught up with all 5,930 events in about a minute. This fragility is a main reason for Pub/Sub ([ADR 002](adr/002-pubsub-not-kafka.md)).

**The stream lost 86 events.** *Saw:* the batch and streaming reliability tables agreed on all 18 rows, but the batch table had one extra row with no carrier and no date, covering 86 shipments. *Found:* those raw events used `carrier_code` and `occurred_at`, the partner feed's schema v2. Spark kept them with empty fields; the stream dropped them for having no `event_time`. *Changed:* I map v2 to v1 with `COALESCE` in the silver layer, and the gold table then counted all 727 shipments correctly. The same fix is in the clean view in [`platform/`](../platform).

**The freshness alert took 9 minutes.** *Saw:* with a 3-minute threshold, the email arrived about 9 minutes after a test event. *Found:* the delay was three times the threshold, because Pub/Sub metrics reach Cloud Monitoring a few minutes late. *Changed:* the threshold is now 45 minutes, leaving 15 minutes before the target breaks, and I added two alerts for the ocean path in [`platform/`](../platform).

Smaller problems were quicker to solve. Billing wasn't linked in session 4, so I ran the pods on minikube first and moved them to GKE later; `docker push` failed in Cloud Shell, so I build images with `gcloud builds submit`; and CI caught a broken Terraform file and an untested `transforms.py` before they reached `main`. Deploying my own design on 19 December found two more: the clean view returned 0 rows because it compared `mode` with `'ocean'` while events say `OCEAN` (fixed with `UPPER`), and the first `terraform apply` failed because a new bucket permission needs about a minute to take effect.

The common lesson is that each failure only showed up when I measured or compared something: two tables, two timestamps, or a row count after deploying. That is why I measured my own design instead of trusting the Terraform plan.

## 4. Meeting the targets: freshness, reliability, budget

| Target | What I measured | How I measured it | Result |
|------|-----------|-----------|-----------|
| Freshness: under 1 hour | Course platform: about **4 s**. My design: **worst of 15 checks under 1 s**, so p95 under 1 s | Age of the newest event against the current time: 3,727 rows in `live_events` ([dataflow.md](dataflow.md)); 760 events over 6 minutes on 19 Dec ([platform-test.md](platform-test.md)) | **Met.** Alert at 45 minutes. The clean view removed all 34 duplicates (726 events) |
| Reliability: 75% on time, every lane | **1 of 4 lanes**: SGSIN → BEANR 100%, DEHAM → USNYC 63.3%, NLRTM → USHOU 63.2%, KRPUS → USLGB 45.7% | `reliability.sql` on October shipments ([metrics.md](metrics.md)) | **Missed on 3 lanes, by 11.7 to 29.3 points**, because of the carriers (NWL: 0 of 9 on time on KRPUS → USLGB). Fix: carriers above 75% (HRZ: 77.3%) and a predicted arrival |
| Budget: $90 a month | Measured: **€21.33** spent 16 Nov to 9 Dec. Estimated: **$320** a month if run 24/7 | Billing report without credits; list prices ([cost-estimate.md](cost-estimate.md)) | **Course platform missed by about $230**; €17.07 was the GKE fee with 0 nodes. My design: **under $10, estimated** |

The reliability miss is the platform doing its job: showing which carriers are late. In session 9 a model that knows the carrier predicted delays with 0.676 accuracy against 0.569 for always guessing "on time".

## 5. The redesign

The evolution brief turns the platform into a product for 25 shippers with about four times today's events, at $45 per shipper ($1,125 a month). It adds a daily predicted arrival for each open container and a quarterly carrier scorecard that never changes once sent (`docs/redesign/impact.md`).

![v2: proposed for 25 shippers](architecture/report-v2.png)

*Figure 2. v2 for 25 shippers. Orange is new, blue is kept but used differently, dashed comes later. Full-size version with the cost per part: [`v2-proposed.png`](architecture/v2-proposed.png).*

I kept Pub/Sub, BigQuery, the raw archive and `reliability.sql`. I removed Kafka, GKE, Dataflow and Dataproc, because they are always on or tied to one zone, which cannot reach 99.5% availability. Each change has an ADR:

- **Data separation (ADR 004):** shared tables clustered by `shipper_id`, a dataset of views per shipper, and one archive folder per shipper, so a deletion is one script. Rejected: a project per shipper, and row-level security alone.
- **Predicted arrival (ADR 005):** a BigQuery ML model run at 06:00, showing last month's accuracy, with the simple baseline where the model doesn't beat it.
- **Scorecard (ADR 006):** computed at a fixed cutoff, stored append-only, the sent file kept with object retention.
- **Staying up (ADR 007):** regional services survive a zone; a warm standby in a second region covers a region loss.
- **Benchmark (ADR 010):** shown only on lanes with at least 5 shippers and none above 40% of the shipments.
- **Team and API (ADR 008, 009):** dev, staging and prod through CI; a read-only API on Cloud Run with a key and quota per shipper, added last.

**Cost:** about **$173 a month, $6.90 per shipper**, around 15% of the budget, at list price with a 20% buffer (`docs/cost-estimate.md`). The 26th shipper adds about $3.40; at ten times the volume, incremental rebuilds keep BigQuery inside the budget (`docs/what-if.md`).

**Migration:** six phases with old and new side by side and counts compared per shipper and day (`docs/redesign/migration-plan.md`). The riskiest step is replacing Kafka and Dataflow, since every event passes through it: one week of dual writes, then two weeks of hourly counts checked against the archive. Rollback is pointing the ops view back at the old tables.

**What I changed after the board.** The board found my estimate of $79 to $93 too low to be credible. Reviewing it, I agreed and made three changes. I added the warm standby (about $40), because a 4-hour rebuild after a region loss exceeds the 3.6 hours a month that 99.5% allows. I added costs I had missed, such as CI minutes, Secret Manager and Artifact Registry (about $13). And I added a 20% buffer, because BigQuery queries are my least certain cost. I also deployed my design and measured it rather than relying on estimates ([platform-test.md](platform-test.md)), which found the `OCEAN` bug. I still don't add Dataflow or Kafka: they would cost more without meeting the 1-hour target any better.

### Where to find the evidence

| What | Where in my fork |
|------|------------------|
| Decisions (ADR 001 to 010) | [`docs/adr/`](adr/) |
| My design in Terraform, and the measurement script | [`platform/`](../platform), [`platform/measure_freshness.sh`](../platform/measure_freshness.sh) |
| Test of my design on 19 December | [`docs/platform-test.md`](platform-test.md) |
| Cost, the 26th shipper and the 10× case | [`docs/cost-estimate.md`](cost-estimate.md), [`docs/what-if.md`](what-if.md) |
| Redesign: requirements, diagram, migration | [`docs/redesign/`](redesign/), [`docs/architecture/v2.md`](architecture/v2.md) |
| Prompts I used | [`project/prompts/`](../project/prompts/) |
