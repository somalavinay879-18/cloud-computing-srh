# AI use statement and key prompts

| | |
|---|---|
| **Student** | Vinay Somala |
| **Module** | Cloud Computing and Data Architectures, SRH Hamburg, winter 2026 |
| **Launch customer** | SHP02 Nordic Home |
| **AI tool** | Claude (Anthropic), chat interface |
| **Period** | Session 3 to the hand-in on 20 December 2026 |

## 1. Scope of AI use

**Used for:** explaining concepts and workshop steps, suggesting commands, drafting documents (docs, ADRs, the report, the README and the slides) from my own results, and reviewing my fork against `project/report-template.md` and `project/marking.md`.

**Not used for:**
- **Running anything.** All commands ran in my own Cloud Shell, in project `thematic-fort-515117-a6`. The AI had no access to my Google Cloud project or my GitHub account.
- **Producing results.** Every figure in the hand-in (4 s, 1 of 4 lanes, €21.33, under 1 s, 726 events) comes from my own queries, billing report or test run.
- **Committing.** I applied every change in my clone, reviewed it and pushed every commit myself.
- **Secrets.** No keys, tokens or `terraform.tfvars` were shared in a prompt.

Prompts below are paraphrased in clear English and keep the meaning of what I typed. "[the lecturer]" replaces a name.

## 2. How I verified AI output

1. **Numbers:** each figure traced back to the query result, billing report or test output it came from.
2. **Rules:** drafts compared with the report template, the marking criteria and the evolution brief.
3. **Consistency:** the README, report, ADRs and slides checked against each other.
4. **Behaviour:** my own design deployed and measured, instead of relying on the AI's estimates.

## 3. Prompt log

| # | Phase | Prompt (paraphrased) | AI output | My verification and decision |
|---|---|---|---|---|
| 1 | Build, S3 | "Here is the session 3 workshop; my launch customer is SHP02 Nordic Home. Walk me through it." | Fork steps, delay-per-lane query, drafts of `metrics.md`, the diagram, ADR 001 | Commits showed the wrong author (my other GitHub account). Fixed the git email, amended and force-pushed |
| 2 | Build, S4 | "Write `docs/kubernetes.md` from these outputs." | Paste blocks with nested code blocks | The paste corrupted the file; rewrote it in shorter blocks. Ran the session on minikube first (billing closed, approved by the lecturer), then on GKE |
| 3 | Build, S8 | "Give me complete replacement files for `lambda-vs-kappa.md` and `kubernetes.md`." | Full replacement files | The draft chose Kappa, contradicting my ADR 001. Changed it to Lambda with the cost reasoning; marked minikube and GKE outputs |
| 4 | Build, S9 | "Continue with session 9." | Databricks bronze, silver and gold steps | Kept the schema v2 → v1 mapping in silver after the 86 dropped events in session 8; gold then counted all 727 shipments |
| 5 | Redesign, S11 | "Draft the impact table, v2 diagram, ADRs, cost at 25 shippers and migration plan." | Drafts of all five, ADRs 004 to 008 | Compared with the lecturer's hand-in slide; added the missing cost per shipper to ADR 004 |
| 6 | Redesign, S11 | "Base the README on my own results, so it is not the same as everyone else's." | A v2 README section | Used only my own results: €21.33 (€17.07 GKE fee at 0 nodes), the 86 dropped events, HRZ and NWL per lane, the 9-minute alert test |
| 7 | Review, S11 | "Check my fork against the lecturer's GitHub instructions." | A gap check against `project/marking.md` | Found this file empty and report section 5 missing; added both |
| 8 | Redesign, S12 | "I can't find v1 in my README." | A v1 diagram and a README line | The image path was wrong (`architecture/`, not `docs/architecture/`); fixed it |
| 9 | Cost, S13 | "Assume all free trials and credits are used up. Price everything at list price." | List prices incl. alerting, logging, Looker Studio Pro | Added the missing alerting and logging; the design stayed the same |
| 10 | Cost, S13 | "The budget is $90. Get v2 under it." | v2 at $79, API scaling to zero | Accepted the trade-off (slow first API call); revised after the board (#11) |
| 11 | Board, 16 Dec | "The lecturer said my estimate is too low. Compare it with a classmate's and raise it, with a reason for every line." | A line-by-line review | Kept only additions with a purpose: warm standby in a 2nd region (a 4-hour rebuild broke the 3.6 h a month that 99.5% allows), missed costs (CI, Secret Manager, Artifact Registry, state bucket), 20% buffer. Rejected Dataflow and Kafka (the target is 1 hour). $93 → about $173 |
| 12 | Validation, 19 Dec | "Compare my project with my classmate's, then complete what mine is missing." | Deployment and measurement steps for `platform/` | Deployed 22 resources with Terraform and measured: under 1 s behind, 34 duplicates removed (726 events). The clean view returned 0 rows (`'ocean'` vs `OCEAN`); fixed with `UPPER`, re-applied, verified, then destroyed everything |
| 13 | Report, 19 Dec | "Write the report in my own plain voice, following the template and the marking, within 4 pages." | A 4-page report with "saw / found / changed" per problem | Checked every number against my docs and test. A classmate's report exposed one claim as too strong; `docs/metrics.md` confirmed KRPUS → USLGB needs a new carrier (best HRZ, 61.9%) |
| 14 | Report, 19 Dec | "The diagrams in the report are not readable." | Diagrams redrawn at A4 size | Same content, larger text; full-size versions kept in the repo |
| 15 | Slides, 19 Dec | "Make the final slides with the report's architecture, animated, under 14 slides." | A 13-slide deck following the lecturer's mock board deck | Checked 18 figures against the report; all match |
| 16 | Review, 19 Dec | "Check my whole repo before the hand-in." | Checks of files, tests, CI, links and numbers | Two rows in `what-if.md` still described the design before the board; fixed them |

## 4. Questions to check my understanding

| Question | What I learned |
|---|---|
| Kafka or Pub/Sub, Databricks or BigQuery: which does my project use? Is it within budget? | v1 used Kafka (ocean) and Pub/Sub (air); my design uses Pub/Sub and BigQuery only. v1 run 24/7 would cost about $320 against $90 |
| Is $90 per shipper or for all 25? | $90 is for Nordic Home alone; the redesign allows $45 per shipper, $1,125 for 25 |
| How does my design compare with my classmate's? | Close. Hers measures per-event p95 and lists more trade-offs; mine covers the post-board changes, the riskiest step and rollback, and includes both diagrams |
| What is the shipper API, and why later? | Read-only, Cloud Run behind API Gateway, one key per shipper mapped to its own views, quota per key. Last, because it is the only internet-facing part (ADR 009) |
| How do I explain "under 1 second"? | 15 checks over 6 minutes of how old the newest event in BigQuery was; worst under 1 s. A different method from per-event p95, so not directly comparable |
| Why are there two reports? | `report.md` is the template format with links to evidence; the PDF is the same text laid out on 4 pages |

## 5. AI errors I found and corrected

| Error | How it was found | Correction |
|---|---|---|
| Wrong git author email | Commit author on GitHub | Email fixed, commit amended |
| Kappa chosen in `lambda-vs-kappa.md` | Contradicted ADR 001 | Changed to Lambda with cost reasoning |
| Estimate of $79 to $93 for 25 shippers | Board feedback, then a line-by-line review | Raised to about $173, every line justified |
| Clean view compared `mode` with `'ocean'` | My deploy test: 0 rows | `UPPER(...) = 'OCEAN'`; 726 rows after the fix |
| Report claimed every failing lane had a carrier above 75% | Comparison with a classmate's report and `docs/metrics.md` | KRPUS → USLGB now "needs a new carrier" |

## 6. Reflection

The AI made drafting fast, but every error above only showed up when its output was compared with something I had run or measured. My rule for the hand-in was therefore simple: no number goes in unless I can point to where it came from.
