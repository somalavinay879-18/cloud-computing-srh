# Migration plan

From today's platform (Kafka on GKE, Dataflow, Dataproc, one flat raw archive, one shipper) to v2 (`docs/architecture/v2.md`), without losing data. First outline; finished in session 12.

## Phases

| Phase | What changes | What keeps running meanwhile | How you know it worked | How you'd undo it |
|---|---|---|---|---|
| 0. Foundations | Terraform state to a Cloud Storage bucket; dev, staging and prod projects; CI runs `plan` on pull requests and `apply` on merge (Workload Identity Federation) | Everything, unchanged | `terraform plan` in CI shows no changes on prod; a test change goes dev → staging → prod through a pull request | Keep using the local state files (copied, not deleted) |
| 1. Archive per shipper | Pub/Sub Cloud Storage subscription writes to `raw/shipper_id=.../dt=.../`, dual-region. Old archive copied into the new layout | Old archive kept read-only; Dataflow still writes to it | Count of events per shipper per day is the same in old and new archive | Point readers back to the old archive; delete the new bucket |
| 2. Pub/Sub instead of Kafka | Generator publishes ocean events to Pub/Sub as well as Kafka (dual write) for one week | Kafka, Dataflow and the live table | Events per shipper, carrier and day match between the old live table and new bronze | Stop the Pub/Sub publish; Kafka never stopped |
| 3. BigQuery instead of Dataflow and Dataproc | Bronze → silver → gold by scheduled queries (`reliability.sql` with the v2 fix); old and new run side by side for two weeks | Old reliability tables | Same on-time rate per carrier per day in old and new (as in session 8, where batch and replay matched) | Switch the ops view back to the old tables |
| 4. Multi-tenant serving | Views dataset per shipper, ops view, benchmark, predictions, scorecards; later the API | Nordic Home keeps its old ops view until it signs off the new one | A test shipper's login and API key return zero rows of another shipper | Remove the view datasets; shared tables are untouched |
| 5. Switch off | Delete GKE, Kafka, Dataflow, Dataproc, old live table; delete the old flat archive 30 days after phase 3 is accepted | v2 only | Budget report shows no GKE, Dataflow or Dataproc spend; region and zone drill passes | Before deleting, rebuild is still possible from the new archive |

## The data

- **What moves, and how:** the raw archive is copied into per-shipper prefixes; every table in v2 is rebuilt from the archive, not copied, so the v2 mapping and dedupe apply to all history. Live events during the switch come from the one-week dual write.
- **How you check nothing was lost:** per shipper, per day: event count and count of distinct `shipment_id` in old and new; arrived shipments and on-time rate per carrier and lane in the old and new reliability tables.
- **What you delete, and when:** the old flat archive and old tables 30 days after phase 3 is accepted. A departing shipper: its archive prefix, its rows in every table, its view dataset and scorecard files, within 30 days of the request.

## Cost while you migrate

Old and new run side by side for about three weeks (phases 2 and 3). The old platform costs about $250 to $320 a month if it runs all the time, the new one about $93, so roughly **$300 extra once**, then the old cost stops in phase 5.
