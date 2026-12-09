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

## My choice for SHP02 Nordic Home: Kappa

Nordic Home needs reliability data that is at most 1 hour old, at 75% on time on every lane, on a budget of $45 per month.

- **Freshness:** they need the streaming pipeline anyway to stay within 1 hour. With Kappa, that same pipeline also rebuilds history, so there is only one path to run.
- **One codebase:** with Lambda, every change (like the v2 schema) has to be made twice, in Spark and in Beam. Today's mismatch shows what happens when the two paths drift apart.
- **The replay worked:** it rebuilt the same numbers as the batch job for every carrier and day.

**Risks and what I would watch:**
- Kappa depends on Kafka keeping the whole log. Retention must be long enough to replay, and the GKE node is the largest cost, so it has to fit within $45/month.
- Before relying on it, fix `parse_event` so v2 partner events are mapped, not dropped. Otherwise Nordic Home's numbers will be missing shipments.
- I would keep the raw archive in Cloud Storage as a cheap backup. If the Kafka log is ever lost, a one-off batch job can still rebuild the table.