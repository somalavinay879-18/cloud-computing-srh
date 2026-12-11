# ADR 008: Dev, staging and prod projects, deployed only through pull requests and CI/CD

## Status
Proposed

Date: 2026-12-10

## Context
Five new engineers will work on the platform. Nobody may try a change on the platform shippers use, nothing in production may change by hand, and anyone on call must know what to check when an alert fires at 3 a.m. Today there is one project, Terraform state lives in files in my Cloud Shell, and CI (session 10) only checks formatting, validation and Python tests; I still apply by hand.

## Options considered
1. **One project, separate datasets per environment:** cheapest, but a mistake in dev can still touch prod resources and IAM.
2. **Three projects (dev, staging, prod) from the same Terraform, state in Cloud Storage, `plan` on pull requests and `apply` on merge through Workload Identity Federation.**
3. **Option 2 with a separate project per engineer:** more freedom to experiment, but many small bills and more to clean up.

## Decision
We chose **option 2**:
- One Terraform root with an `env` variable creates the same platform in `freight-dev`, `freight-staging` and `freight-prod`. State lives in a versioned Cloud Storage bucket with one prefix per environment, so it is shared and locked.
- GitHub Actions signs in to Google Cloud with **Workload Identity Federation**, so there are no service account keys in GitHub. Each pull request runs `terraform plan` for staging and prod and shows it in the pull request.
- A merge to `main` applies to staging automatically; prod is applied by the same pipeline after one approval. Nobody has write access to prod in the console; break-glass access is logged.
- `main` is protected: the terraform and python checks must pass and one reviewer must approve.
- Every alert has a `documentation` block that links to a runbook in `docs/runbooks/`: what the alert means, what to check first, how to switch to the 2nd region (ADR 007) and who to call next.

## Consequences
- **Cost:** dev and staging use small synthetic data and scale to zero: about $15 a month, **about $0.60 per shipper**. CI on GitHub Actions is free at this scale.
- **Freshness:** not affected. A change reaches prod in about 30 minutes, after review.
- **Complexity:** three projects, a state bucket, Workload Identity Federation and runbooks to keep up to date. A new engineer can deploy only through a pull request.
- **What gets harder:** quick fixes in production are no longer possible by hand; an urgent fix still goes through a pull request, with the approval step shortened by the on-call engineer.
