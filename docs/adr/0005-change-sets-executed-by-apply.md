# 0005 - `deploy` prepares change sets, `apply` executes them

**Date:** 2026-12-23. **Status:** Accepted.

## Context

A merge should not change AWS before someone reads what would change. The approval does not use environment reviewers.

## Decision

`deploy` runs on `main` and only creates CloudFormation change sets. `apply` is started by hand with the identifier of a
plan and executes them. The GitHub environment `infra` accepts only `main` and has no required reviewer.

## Consequences

- Starting `apply` is the approval.
- `apply` refuses a plan that is no longer the newest one of `main`.
- On the first deployment, `apply` creates and executes the edge change set, because it needs an output of the
  application stack.
