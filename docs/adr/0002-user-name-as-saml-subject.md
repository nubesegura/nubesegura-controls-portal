# 0002 - The user name is the SAML subject

**Date:** 2026-12-24. **Status:** Accepted.

## Context

The API looks up the user in the Identity Store by the exact user name. The display name contains spaces, which Cognito
does not accept in a user name.

## Decision

The SAML application sends `${user:subject}` as Subject, format `unspecified`, with no other attribute. The user pool is
case sensitive, and the API compares the user name exactly.

## Consequences

- `${user:preferredUsername}` must not be used.
- No name, email or group attribute is sent to the portal.
