# Lambda vs Kappa: carrier reliability per day

Session 8. The same table, carrier reliability per day, built twice from the same events using one SQL file (`reliability.sql`).

| | Lambda: batch job (Spark on Dataproc) | Kappa: replay (Dataflow over the Kafka log) |
| --- | --- | --- |
| How long to rebuild the table? | About 6 min: about 4 min to create the cluster, then 2 min for the job | About 20 min: about 4 min to launch, about 4 min for the worker to start, about 1 min to read all 5,930 events, then an 8 min drain and a few seconds in BigQuery |
| What does it cost to run? | Low: a small Dataproc cluster for about 10 min, deleted right after. It reads the archive in Cloud Storage, so Kafka does not need to be running. | Low per rebuild: 1 Dataflow worker for about 20 min. However, Kafka (the GKE node) must be running and must keep the whole log, which is the bigger standing cost. |
| How much code to maintain? | More: a second code path (`reliability_job.py`, `run-batch.sh`, cluster setup) next to the streaming pipeline we already run | Less: no new pipeline. It reuses the session 7 streaming code with `--replay`, plus one BigQuery query |
| Do the tables match? | Yes for all 18 carrier-day rows (6 carriers, 1 to 3 Dec): same counts and same on-time share. The batch table has one extra row. | Same 18 rows; the extra row is missing |

## Why the tables don't match completely

The batch table has one extra row: carrier NULL, date NULL, 86 shipments arrived, 0.593 on time.

These are the schema v2 events from the partner feed. They use `carrier_code` and `occurred_at` instead of `carrier` and `event_time`.

- **Spark (Lambda)** reads the raw archive with a schema that includes both versions, so it keeps these events, but with `carrier` and `event_time` left empty. They end up grouped into one row with no carrier and no date.
- **The streaming pipeline (Kappa)** drops events with no `event_time` in `parse_event`, so they never reach `replay_events`.

So the query is not the cause. The difference comes from how each path parses the data. Neither table is fully correct: Lambda keeps the 86 shipments but can't say which carrier or day they belong to, and Kappa loses them entirely. The fix is to map v2 to v1 (`COALESCE(carrier, carrier_code)`, `COALESCE(event_time, occurred_at)`) in one place, ideally in `parse_event`, so both paths see the same events.

## My choice for SHP02 Nordic Home: Lambda

Nordic Home needs reliability data that is at most 1 hour old, at 75% on time on every lane, on a budget of $90 per month (raised from $45 on 11 December). This stays consistent with ADR 001 and my session 7 note in `dataflow.md`.

- **Budget:** Kappa needs Kafka (the GKE node) and a streaming job running all the time, just so the log can be replayed. That standing cost alone (about $115 to $190 a month for Kafka's node and cluster fee) is more than the whole $90 per month. Lambda only needs the raw archive in Cloud Storage, which is cheap, plus a short batch job when we run it.
- **Freshness:** a 1-hour target doesn't need a streaming rebuild. A batch job on the archive every 30-60 minutes meets it. Today it took about 6 minutes from nothing, against about 20 for the replay.
- **Correctness:** the batch path kept the 86 schema v2 events that the stream dropped. With one small fix (`COALESCE(carrier, carrier_code)`, `COALESCE(event_time, occurred_at)`) they get their carrier and date back, and Nordic Home's numbers are complete. Session 9's silver table does exactly this.
- **Rebuilding history:** if the logic changes, we rerun the batch job over the archive. No log retention is needed.

**What it costs us, and how I would handle it:**
- Lambda has two code paths (the streaming pipeline for live views and the batch job for the table), and today's mismatch shows they can drift apart. To limit this, the table logic lives in one SQL file (`reliability.sql`) used by both paths, and the v2 mapping should be in one shared place.
- A Dataproc cluster takes about 4 minutes to create. For a small daily or hourly table, I would run the same SQL directly as a BigQuery scheduled query, or use Dataproc Serverless, so no cluster has to be managed.
- If Nordic Home's freshness target tightens to minutes, I would reconsider Kappa, since the replay rebuilt the same numbers for every carrier and day.
