# ADR 006: Quarterly carrier scorecard computed as of a cutoff and stored append-only

## Status
Proposed

Date: 2026-12-10

## Context
Nordic Home's buyers get a carrier scorecard each quarter: on-time performance per carrier per lane. Once sent it never changes, even if late events arrive afterwards, and any past scorecard must be produced again exactly as sent. At the same time, a shipper that leaves must be deleted within 30 days (requirement 1). The gold reliability table changes whenever late or schema v2 events arrive, so it can't be the scorecard itself.

## Options considered
1. **Re-run the reliability query when asked:** cheap, but the answer changes as late events arrive, so a past scorecard can't be reproduced.
2. **BigQuery time travel or snapshots:** time travel only keeps 7 days; a table snapshot per quarter works, but it keeps the whole table, for every shipper.
3. **Compute as of a cutoff, append to a `scorecards` table, and keep the sent file with object retention:** the query only counts events whose `ingest_time` is before the cutoff, and the result is stored with the quarter, cutoff, sent time and the Git commit of the SQL.

## Decision
We chose **option 3**:
- The scorecard job runs on the first working day after a quarter, with a cutoff at 00:00 UTC that day. Its result is appended to `scorecards`; the job never updates or deletes rows, and only the offboarding service account may delete.
- The file sent to the buyers (CSV and PDF) is stored in a Cloud Storage bucket with **object retention in unlocked mode**, so it can't be overwritten or deleted by mistake, but the offboarding script can still remove it if Nordic Home leaves.
- To reproduce a scorecard: read its rows from `scorecards`, or, as a check, rerun the SQL at the stored commit over the raw archive with the stored cutoff. Both must give the same numbers.
- Late events still update the live reliability table. If they would change a sent figure by more than 2 points, the next scorecard notes it.

## Consequences
- **Cost:** a few hundred rows and two small files per quarter: **under $0.05 per shipper per month**.
- **Freshness:** not affected; the scorecard is quarterly by design.
- **Complexity:** the reliability SQL needs an `ingest_time` filter, and the raw archive must keep `ingest_time` for every event. A test in CI reruns last quarter's scorecard and compares it with the stored one.
- **What gets harder:** "never changes" holds only while Nordic Home is a customer: deletion on request wins (see `docs/redesign/impact.md`). Fixing a real error in a sent scorecard means sending a new version with a note, not editing the old one.
