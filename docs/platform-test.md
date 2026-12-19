# Testing my Nordic Home design (`platform/`), 19 December 2026

After the board I deployed my own design, not only the workshop platform, and measured it. Project `thematic-fort-515117-a6`, region `europe-west3`.

## What I ran

1. `terraform apply` in [`platform/`](../platform): 22 resources (topic, dead-letter topic, BigQuery and Cloud Storage subscriptions, raw table, clean and freshness views, IAM, ocean alerts, budget).
2. [`platform/measure_freshness.sh`](../platform/measure_freshness.sh): about 6 minutes of ocean events at 2 a second with 5% duplicates, and 15 freshness checks, one every 20 seconds.
3. `terraform destroy`, so nothing keeps billing.

## Results

| Check | Result | Target |
|---|---|---|
| Freshness (newest event against the current time) | **15 of 15 checks under 1 second behind** (best, median and worst all 0 s at 1-second resolution; with 15 checks the worst is above p95). `ocean_events_clean` is a view, so it is just as fresh as the raw table | under 1 hour: **met** |
| Rows in BigQuery | 760 | |
| Distinct events | 726, so 34 duplicates (4.5%; the generator sent 5%) | |
| Rows in the clean view | **726**, one per event, after the fix below | duplicates removed: **met** |
| Raw archive | 8 files in `gs://<project>-raw/ocean-events/` | archive kept: **met** |

## What went wrong, and what I changed

- **The clean view kept 0 rows.** The generator sends `"mode": "OCEAN"` in capitals and my view compared with `'ocean'`. Validation and CI can't catch this; only real data can. I changed the filter to `UPPER(...) = 'OCEAN'`, ran `terraform apply` (1 changed) and the view showed 726 rows.
- **The first apply failed on the archive subscription.** Pub/Sub didn't yet have permission on the bucket: the IAM grant takes a minute to take effect. Running `terraform apply` again a minute later worked. Lesson: after granting IAM, wait before using it.

The alerts were deployed but not fired in this test; the session 10 alert test (email about 9 minutes after an event) showed how alerts behave.
