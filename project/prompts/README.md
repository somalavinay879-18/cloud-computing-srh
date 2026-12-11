# Key prompts

I used Claude (Anthropic) as an assistant during the workshops: it read the workshop files in the course repo, suggested commands, and drafted docs from my own results. I ran every command myself in Cloud Shell, checked the output, and pushed every commit myself. Below are the key prompts and what I changed.

| Session | My prompt | What I got | What I changed, and why |
|---|---|---|---|
| 3 | "[link to the session 3 workshop] 2nd is mine" (SHP02 Nordic Home) | Steps to fork the repo, the delay-per-lane query, and drafts of `metrics.md`, the diagram and ADR 001 | The git email it set belonged to my other GitHub account, so my commit showed the wrong author. I changed the email and amended and force-pushed the commit, so the work is credited to somalavinay879-18 |
| 4 | Asked it to write `docs/kubernetes.md` from my outputs | Paste blocks with code blocks inside other code blocks | The paste broke and the whole chat text went into the file. I overwrote it with shorter blocks. My billing account was closed, so with my lecturer's approval I ran session 4 on minikube first and redid it on GKE later |
| 8 | "give me full replacement code" for `lambda-vs-kappa.md` and `kubernetes.md` | Full replacement files | My first note chose Kappa, which contradicted my ADR 001 (Lambda) and my $45 budget. I changed it to Lambda and added the cost reasoning. I also marked which outputs came from minikube and which from GKE |
| 9 | "continue session 9" | The Databricks steps | I kept the schema v2 → v1 mapping in silver after seeing the 86 dropped events in session 8. The gold table then counted all 727 shipments |
| 11 | "ok continue our next session", then "ok do it" | Drafts of the impact table, v2 diagram, ADRs 004 to 008, cost at 25 shippers and the migration plan | I compared them with Shyam's "What you hand in" slide and added the cost per shipper that ADR 004 was missing |
| 11 | "he said the architecture diagram and all in the README should be clear and not the same as others, because everyone uses Claude" | A README section for version 2 | I based it on my own results instead of generic text: €21.33 spent (€17.07 of it the GKE cluster fee at 0 nodes), the 86 dropped events, HRZ and NWL per lane, and my 9-minute alert test |
| 11 | "its my college thing, go to the GitHub instructions of Shyam, check clearly" | A check of my fork against `project/marking.md` | It found this file was empty and section 5 of my report was missing; I added both |
