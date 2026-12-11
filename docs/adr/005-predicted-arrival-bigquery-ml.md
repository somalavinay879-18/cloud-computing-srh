# ADR 005: Predicted arrival dates with BigQuery ML, with last month's accuracy

## Status
Proposed

Date: 2026-12-10

## Context
Nordic Home wants, every morning, a predicted arrival date for each open container, and how accurate last month's predictions were. Its planners act on these predictions to plan store openings, so they must know when to trust them. Today three of its four lanes miss 75% on time (`docs/metrics.md`), and delays of 2 to 4 days are common on KRPUS → USLGB and DEHAM → USNYC. In session 9 a first carrier delay model in Databricks reached 0.676 accuracy against a 0.569 baseline.

## Options considered
1. **Carrier schedule only:** show the carrier's planned arrival. Free, but it is exactly what is late today.
2. **Historical average delay per carrier and lane:** planned arrival + the average delay. Simple SQL, easy to explain, but the same for every container on a lane.
3. **BigQuery ML model:** a boosted tree regression of delay hours from carrier, lane, vessel, departure delay so far and month, trained on the gold tables.
4. **Vertex AI or Databricks with MLflow:** more model choice and tracking, but a second platform and a bill per endpoint.

## Decision
We chose **option 3, with option 2 as the baseline it must beat**:
- The data is already in BigQuery, so no data leaves the platform and no endpoint runs all the time.
- The model is retrained weekly; a scheduled query at 06:00 writes one row per open container to an append-only `predictions` table (prediction date, predicted arrival, model version).
- When a container arrives, its predictions are compared with the real date. An `accuracy` table per lane and carrier holds last month's share within ±24 hours and the mean error, next to the baseline's.
- A **trust flag** is shown next to each prediction: "low confidence" when last month's accuracy on that lane and carrier is below 70%, or when there were fewer than 10 past shipments. Planners see this flag in the ops view.
- If the model doesn't beat the baseline on a lane, the baseline is shown for that lane instead.

## Consequences
- **Cost:** about $5 a month for all shippers (training and daily predictions on a few GB), so **about $0.20 per shipper**. The same model serves every shipper; each sees only its own containers through its views (ADR 004).
- **Freshness:** predictions are refreshed daily at 06:00, as asked. The live table still shows events within the hour.
- **Complexity:** a weekly training job, a daily prediction job and an accuracy job to monitor. An alert fires if the 06:00 job fails or accuracy drops by more than 10 points.
- **What gets harder:** BigQuery ML offers fewer model types than a full ML platform. The predictions table grows every day and must be included when a shipper is deleted.
