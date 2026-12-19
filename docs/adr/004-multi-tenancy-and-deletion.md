# ADR 004: Shared tables clustered by shipper, one dataset of views per shipper, archive per shipper

## Status
Proposed

Date: 2026-12-10

## Context
The platform goes from one shipper (SHP02 Nordic Home) to 25, with about four times today's events. Three requirements decide how data is stored:
- No shipper may ever see another's data, including in a shared table or dashboard.
- A shipper that leaves must be deleted everywhere within 30 days, including the raw archive.
- Adding the 25th shipper must be routine, not a redesign.

Budget: Nordic Home's launch budget is $90 per month, and the brief allows half of it as the average per shipper: $45, so $1,125 a month for 25. Data stays small: about 100,000 events a day for all 25, a few GB a month. Every event already carries `shipper_id`.

## Options considered
1. **One project per shipper:** the strongest separation, but 25 copies of every pipeline, 25 sets of Terraform to apply, and the benchmark has to read across 25 projects. Onboarding means a new project every time.
2. **One dataset per shipper for all layers:** clear separation in BigQuery, but every scheduled query runs 25 times, and the benchmark has to union 25 datasets.
3. **Shared tables with row-level security:** one table per layer, a row access policy per shipper. Simple to run, but any mistake in a policy shows everything, and shippers still get access to the shared table.
4. **Shared tables clustered by `shipper_id` (internal only) + one dataset of authorized views per shipper:** the pipelines run once for everyone; each shipper's users, its dashboard and its API key only have access to its own dataset, whose views filter on its `shipper_id`.

## Decision
We chose **option 4**, with the raw archive stored as `raw/shipper_id=<id>/dt=<day>/` in Cloud Storage:
- Shippers never get access to a shared table, so a wrong filter in a dashboard can't leak another shipper's rows. The view is the only door.
- Pipelines, the benchmark and the ML model run once over all shippers, so cost grows with data, not with the number of shippers.
- Deletion is one script: delete the shipper's archive prefix, `DELETE ... WHERE shipper_id = X` on each table (cheap, because tables are clustered by `shipper_id`), drop its view dataset and scorecard files. BigQuery's time travel and fail-safe (7 + 7 days) end within the 30 days.
- Onboarding is one Terraform module call (dataset, views, API key, labels) and one row in a `shippers` table: under an hour.

## Consequences
- **Cost:** about $1.40 per shipper per month (its events, archive, storage and queries: $0.08 + $0.20 + $0.12 + $1.00 in `docs/cost-estimate.md`), inside the $6.90 total per shipper. About the same as one shared platform; clustering keeps per-shipper queries and deletes small. No per-shipper compute.
- **Freshness:** unchanged; views read the same hourly gold tables, so Nordic Home keeps its 1-hour target.
- **Complexity:** 25 view datasets to manage, all from one Terraform module. A test in CI checks that every view filters on `shipper_id` and that a test shipper's key returns no other shipper's rows.
- **What gets harder:** a shipper that wants its own encryption keys or its own region would need option 1 for that shipper. Deleting from the shared tables rewrites data, so offboarding runs as a monthly batch, not instantly.
