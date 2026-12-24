# 0003 - Catalog and exceptions are separate

**Date:** 2026-12-22. **Status:** Accepted.

## Context

Exceptions are confidential. The catalog is shown to more users.

## Decision

Catalog and exceptions have separate routes, functions, roles and storage paths. Publishers invoke a validation function
and declare what they send; they never write to the bucket.

## Consequences

- An error in the catalog cannot expose the exceptions.
- A rejected publication keeps the last valid document, and exceptions cannot be stored as a catalog.
- Three functions instead of one.
