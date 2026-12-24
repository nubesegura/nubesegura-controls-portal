# 0004 - AWS SAM, one environment, trunk

**Date:** 2026-12-22. **Status:** Accepted.

## Context

The repository has code and a site to package. The portal is a small read-only service that runs in Shared Services. A
second environment would need a second login application and data set.

## Decision

AWS SAM, one environment (`org`) and one deployed branch, `main`. Two stacks: the application in us-east-2, and in
us-east-1 what CloudFront requires there.

## Consequences

- Changes are proven locally with fake data before they are deployed.
- There is no `dev` environment to try a change in AWS first.
