# Week 3: one platform, two architectures, and a lakehouse

Launch customer: **SHP02 Nordic Home**. Ocean only, 4 lanes. Targets: freshness **1 hour**, reliability **75% on time on every lane**, budget **$90 per month** (raised from $45 on 11 December 2026).

## Both versions work

| | Lambda | Kappa |
| --- | --- | --- |
| Speed layer | Ocean events → Kafka on GKE, air events → Pub/Sub → **Dataflow** (session 7) → `freight.live_events`, about 4 s behind | Same |
| Rebuilding the table | **Spark on Dataproc** reads the raw archive in Cloud Storage and writes `carrier_reliability_batch` (about 6 min incl. cluster) | **Dataflow** replays the whole Kafka log with `--replay` into `replay_events`, then BigQuery writes `carrier_reliability_stream` (about 20 min incl. drain) |
| Logic | One SQL file, `reliability.sql`, used by both paths | |

Both paths ran end to end on Google Cloud and produced the same carrier reliability table for all 18 carrier-days (6 carriers, 1 to 3 Dec).

## What the comparison showed

- **Session 8 (batch vs replay):** all 18 carrier-day rows matched exactly. The batch table had one extra row with carrier NULL and date NULL (86 shipments). These are the partner feed's **schema v2** events, which use `carrier_code` and `occurred_at`. Spark kept them with empty columns, and the streaming pipeline dropped them in `parse_event`. Neither table was fully correct.
- **Session 9 (gold table in Databricks):** in silver I mapped v2 to v1 (`COALESCE(event_time, occurred_at)`, `COALESCE(carrier, carrier_code)`) instead of throwing those events away. Bronze had 6,230 messages; silver kept 6,196 (one row per real event, 726 of them v2). The gold table has **no NULL row**: the 86 shipments now belong to their carrier on 3 Dec (for example ATL 20 → 29, KST 39 → 59, NWL 37 → 56). The total is still 727 arrived shipments, the same as the batch table.
- **Which one I'd show the exec:** the gold table. It is the only one of the three that counts every shipment and knows whose it is. On 3 Dec it also changes the picture for some carriers: NWL rises from 75.7% to 80.4% on time.
- **Time travel:** I overwrote silver with ATL's 901 events on purpose, found the previous version in `DESCRIBE HISTORY`, and restored it with `RESTORE TABLE ... VERSION AS OF`. The Delta transaction log makes this possible; a plain Parquet folder can't do it.
- **First model** (will a shipment report a delay? 679 arrived ocean shipments, 43% delayed):

| Run | Test accuracy | Balanced accuracy |
| --- | --- | --- |
| Always says "on time" (baseline) | 0.569 | 0.500 |
| Lane only | 0.495 | 0.452 |
| Lane + carrier | 0.676 | 0.658 |

The lane alone is worse than guessing "on time". Knowing the carrier is what makes the model useful, which matches session 3: reliability depends mostly on the carrier. That makes it a tool for a **shipper choosing a carrier** at booking time (compare the predicted delay risk of each carrier on a lane), not for an ops team watching ships already at sea, who would need live signals such as a late departure.

## Would a lakehouse fit Nordic Home?

**Where it would fit:**
- Bronze, silver and gold give a clear place to fix data problems once (like the v2 mapping) so every consumer sees the same clean events.
- Delta time travel and history protect against mistakes like today's overwrite.
- Notebooks, SQL and MLflow sit in one place, which helps if Nordic Home later wants delay prediction per carrier.

**Where it wouldn't, for now:**
- The data is small (a few thousand events a day) and is already in BigQuery and Cloud Storage. BigQuery gives us SQL, scheduled queries, time travel (7 days) and BigQuery ML without a second platform.
- A second platform means a second bill, a second login and copying data out of Google Cloud, which doesn't fit $90 per month.

**My choice:** stay on BigQuery for Nordic Home, and take the lakehouse ideas with us: a bronze/silver/gold layout in BigQuery datasets, the v2 mapping in silver, and the gold reliability table built by one scheduled query. A lakehouse like Databricks becomes worth it if data volume grows a lot, or if ML becomes a main product.
