# ADR 003: BigQuery, not a Databricks lakehouse, for Nordic Home's tables

## Status
Accepted

Date: 2026-12-09

## Context
Launch customer: **SHP02 Nordic Home**. Targets: freshness **1 hour**, reliability **75% on time on every lane**, budget **$90 per month** (raised from $45 on 11 December 2026). Data volume is small: a few thousand events a day and about 2 MB of daily files a month.

In session 9 I built the reliability table a third time in **Databricks Free Edition**: bronze, silver and gold Delta tables, time travel, and a first MLflow model (`docs/freight-lakehouse.ipynb`, `docs/week-3.md`). The silver step mapped the partner feed's schema v2 events (`carrier_code`, `occurred_at`) to v1, so the gold table was the only one of three that counted all 727 arrived shipments with the correct carrier and date.

## Options considered
1. **BigQuery only:** everything already lands there. SQL, scheduled queries, 7-day time travel and BigQuery ML are built in.
2. **Databricks lakehouse:** Delta tables with bronze/silver/gold, longer time travel, notebooks and MLflow in one place, but a second platform, and the data has to be copied out of Google Cloud.
3. **Both:** BigQuery for serving, Databricks for data science.

## Decision
We chose **BigQuery (option 1)**, and kept the lakehouse ideas:
- The data is small, and it's already in BigQuery and Cloud Storage. A second platform adds a second bill and a second login, and copying data out of Google Cloud doesn't fit $90 per month.
- The parts of the lakehouse that mattered can be done in BigQuery: a **bronze/silver/gold** layout as three datasets, the **v2 mapping and deduplication in silver** (`COALESCE(carrier, carrier_code)`, `COALESCE(event_time, occurred_at)`, `QUALIFY ROW_NUMBER() ... = 1`), and the gold reliability table built by one hourly **scheduled query** using `reliability.sql`.
- BigQuery's 7-day time travel covers mistakes like the overwrite I tested in Databricks.

## Consequences
- **Cost:** BigQuery storage and queries at this volume cost a few cents a month at list price, with no free tier. Databricks Free Edition only worked because it is free: without it, Databricks bills DBUs on top of the Google Cloud machines it runs on, a second bill for data that already sits in BigQuery.
- **Freshness:** the gold table is rebuilt hourly, inside the 1-hour target. The live table updates within seconds.
- **Complexity:** one platform, one place for access, monitoring and billing.
- **What gets harder:** heavier data science (the carrier delay model reached 0.676 accuracy against a 0.569 baseline) would be easier with notebooks and MLflow. If Nordic Home wants delay prediction as a product, or data volume grows a lot, a lakehouse should be reconsidered in a new ADR.
