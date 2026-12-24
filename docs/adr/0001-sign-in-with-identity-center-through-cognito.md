# 0001 - Sign-in with Identity Center through Cognito

**Date:** 2026-12-22. **Status:** Accepted.

## Context

The users of the organization are in IAM Identity Center. The portal is a website with its own API.

## Decision

A Cognito user pool is the SAML service provider of an Identity Center application and issues short-lived tokens. The API
checks the token and reads the current groups of the user from the Identity Store. Groups are not taken from the token.

## Consequences

- A change of groups or status applies within minutes.
- The SAML application is a manual step (see the [Runbook](../runbook.md)).
- Each API function needs read access to the Identity Store.
- Rejected: groups inside the token; an OAuth customer managed application, which is not meant for website login.
