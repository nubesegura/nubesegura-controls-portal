# Functional description - Controls Portal

The portal is a read-only website. It never creates, changes or deletes a control or an exception.

## Who sees what

Users sign in with their IAM Identity Center user. The server decides the access from the current groups of the user.

| Group | Controls | Exceptions |
|---|---|---|
| `SecOps` | Yes | Yes |
| `Developer-DEV`, `Developer-PR`, `CloudOps-DEV`, `CloudOps-PR`, `FinOps`, `Auditor` | Yes | No |
| Any other group, or none | No | No |

A user in several groups gets the highest access. A disabled user gets no access. A change of groups or status applies
within five minutes.

## Sign-in and session

- Opening the portal without a session starts the Identity Center login. After it, the portal opens the screen that was
  asked for. An exceptions address never keeps its filters or identifiers.
- A failed login shows a message and a "Sign in" button.
- The session lives only in the open page. It is renewed while the login service allows it, for up to 60 minutes. Then a
  new login is needed.
- "Sign out" ends the session, also in other open tabs of the same address.

## Controls

A list of the controls of CloudFormation hooks and Checkov rules. A control that both engines have appears once.

- Search by code, title, description or Security Hub control.
- Filter by platform (AWS or Google Cloud), service, resource type, engine, environment and severity. Search and
  filters are kept in the address.
- The card of a control shows what it is and what it prevents, engines, environments, Regions, the mode of a hook per
  environment (warns, blocks or not published), the related Security Hub control and its severity, the resource and the
  properties it requires, and a compliant and a non-compliant example for CloudFormation and Terraform.
- The examples can be copied. The browser remembers the last tool tab.
- A control that only a hook checks says that Terraform is not covered.

## Exceptions

Only for `SecOps`. The list joins the exceptions of the hooks and of Checkov, ordered by expiry date.

- Active exceptions are shown by default; expired ones with the state filter. An exception with 30 days or less is marked
  "Expires soon".
- Search, and filter by source, control, account, repository and state. These filters stay in memory, not in the address.
- The detail shows the reason, the scope and the expiry, and opens the control.
- Hook exceptions are read live. Checkov exceptions are a published copy, and the screen shows its date.
- The view reads the data again every five minutes and when the tab is shown.

## Incomplete data

- A source that does not answer is named on the screen, and the list says that it is incomplete. It is never shown as an
  empty list.
- A record that does not meet the data contract is left out, and the screen says how many were left out.
- With sample data, every screen shows a "Sample data" strip. All sources are sample or all are real.

## Publishing data

The portal owns no source data. The owners of the catalog and of the Checkov exceptions publish their documents to it;
see [Technical](technical.md#publication).
