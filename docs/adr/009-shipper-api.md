# ADR 009: A small read-only API on Cloud Run behind API Gateway, built after isolation is proven

## Status
Proposed

Date: 2026-12-11

## Context
Requirement 5 of the evolution brief: larger shippers want our data in their own systems, not only on a screen. Each shipper must be able to pull **its own shipment status and carrier reliability**, authenticated, and only ever its own, and **one shipper's heavy use must not slow down the others**. Nordic Home's planners read predictions in the ops view and have not asked for an API by a date. The brief also says we can't do everything at once within budget: $45 per shipper a month on average (half of Nordic Home's $90).

## Options considered
1. **No API, push back:** shippers use the ops view and download CSVs. Free, but it ignores a requirement the larger shippers pay for.
2. **Give each shipper's service account direct BigQuery read access to its own view dataset:** no code to run, and queries can be billed to the shipper's own project. But every shipper needs a Google Cloud project and SQL skills, our view schemas become a public contract we can't change, and quota per shipper is harder to explain.
3. **A nightly file per shipper in Cloud Storage:** cheap and simple, but a day old, so it is not "status".
4. **A small read-only REST API: API Gateway in front of a Cloud Run service** with two endpoints (`/shipments/{id}/status`, `/reliability?lane=`). Each shipper has its own API key mapped to its `shipper_id`; the service reads only that shipper's view dataset (ADR 004).

## Decision
We chose **option 4, scheduled after the per-shipper views are proven (priority "later" in `docs/redesign/impact.md`)**:
- The API reads **only the shipper's own view dataset**, through a service account per shipper, so it can't return another shipper's rows even if the code has a bug. The same CI test as ADR 004 runs against it: a test shipper's key must return zero rows of any other shipper.
- **Heavy use:** API Gateway enforces a request quota per API key, and Cloud Run has a maximum number of instances, so one shipper's burst is throttled instead of slowing the others. Each query is labelled with the `shipper` so the bill shows who used what.
- **Answers come from memory, not from a query per call.** BigQuery bills at least 10 MB for every table a query reads, so a query per API call would cost about $45 a month at 0.75 million calls (7 TiB billed). Instead each Cloud Run instance loads the shipper's small status and reliability views when it starts and reloads them every 15 minutes, then answers every call from memory. Even if all 25 shippers keep an instance busy all month, that is at most about 72,000 reloads (25 × 2,880), about 0.7 TiB, about $4 a month; usually far less, because Cloud Run scales to zero between calls. The idea came from comparing designs with a classmate's (SHP03).
- **Why later:** it is the only part of v2 that faces the internet and holds keys. Building it after isolation is tested in production keeps the riskiest new surface last, and nobody has asked for it by a date.

## Consequences
- **Cost:** about $14 for one always-warm Cloud Run instance and about $2.25 for API Gateway at 0.75 million calls a month, at list prices without free tiers: about **$17 a month, $0.70 per shipper**, already counted in `docs/cost-estimate.md`. At launch Cloud Run runs with **minimum 0 instances**: the first call after a quiet spell waits a few seconds, and the API line drops to about $3, which keeps all of v2 at about $79 a month, under $90 even as a total (`docs/cost-estimate.md`). A warm instance is added only when a shipper's contract asks for fast first calls.
- **Freshness:** the API reads the same gold views as the ops view, at most 15 minutes behind them, so it stays inside the 1-hour target.
- **Complexity:** one small service, keys to issue and rotate at onboarding and delete at offboarding (part of the ADR 004 scripts).
- **What gets harder:** the two endpoints become a contract with shippers. A change to them needs a new version (`/v2/...`), not an edit.
