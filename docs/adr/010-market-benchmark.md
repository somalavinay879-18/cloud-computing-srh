# ADR 010: Market benchmark only on lanes where it can't reveal another shipper

## Status
Proposed

Date: 2026-12-14

## Context
Requirement 6 of the evolution brief, the one the investors pay for: every shipper can see how its carriers perform against the average across all shippers on the same lanes, refreshed daily. No shipper may learn anything about another. On a lane with only one or two shippers, an average gives them away: with two shippers, each can subtract its own numbers from the average and get the other's.

Nordic Home ships on 4 ocean lanes (NLRTM → USHOU, DEHAM → USNYC, KRPUS → USLGB, SGSIN → BEANR). Its own reliability already misses 75% on 3 of them, so a benchmark tells it whether the carrier is bad for everyone or only for Nordic Home. Budget: half of Nordic Home's $90, so $45 per shipper on average (`docs/cost-estimate.md`).

## Options considered
1. **Show the average on every lane:** simplest, but on a lane with two shippers each one can work out the other's on-time rate. Breaks the rule.
2. **Add random noise to the averages (differential privacy):** protects small lanes in theory, but the numbers move every day, buyers can't explain them, and choosing the noise level is a project of its own.
3. **Show a lane only above a threshold:** at least **5 shippers** on the lane and **no shipper above 40%** of the lane's shipments in the period. Otherwise show "not enough data on this lane".

## Decision
We chose **option 3**:
- A daily scheduled query in BigQuery reads `gold` (on-time per carrier, lane and day, all shippers) and writes a `benchmark` table: on-time rate per carrier and lane over the last 90 days, only for lanes that pass both thresholds.
- Shippers never read `gold` directly. Each shipper's view dataset gets one view over `benchmark`, filtered to the lanes that shipper uses (`docs/adr/004-multi-tenancy-and-deletion.md`).
- The thresholds are checked in the same query that builds the table, so a lane that drops below them disappears the next day.

## Consequences
- **Privacy:** with 5 or more shippers and none above 40%, no single shipper's numbers can be worked back out of the average.
- **Cost:** one query a day over `gold`, a few GB scanned: about **$1 a month for all 25**, $0.04 per shipper, already in `docs/cost-estimate.md`.
- **What Nordic Home loses:** some of its lanes may show nothing at first, until enough shippers use them. That is the price of the privacy rule, and I'd tell sales before they promise a benchmark on every lane.
- **Deletion:** a shipper that leaves is removed from `gold`, and the next daily run removes it from the benchmark. Benchmarks already shown are not recalculated.
- **Risk:** the thresholds are a judgment, not a proof. If a lawyer or an investor asks for a stronger guarantee, option 2 is the next step.
