# 0006 - Own address: records owned by the DNS repository, moved in stages

**Date:** 2026-12-24. **Status:** Accepted.

## Context

The portal gets its own name for the site and for the API. Its DNS records belong to `nubesegura-aws-dns`.
CloudFormation can update the API before the distribution.

## Decision

This repository creates no DNS record. Validation and alias records are requested from the DNS repository. A temporary
certificate gives the validation records before the stacks change. The parameter `AddressStage` moves in three steps,
`prepare`, `both` and `own`, without skipping `both`. `apply` turns on the termination protection of both stacks.

## Consequences

- Each step is one change of a word, and its rollback is the previous word.
- The move needs requests to another repository (see [Own address](../runbook.md#own-address)).
