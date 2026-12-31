# Technical description - Controls Portal

Structure and resources are in [Architecture](architecture.md). Operations are in the [Runbook](runbook.md).

## Code

| Path | Content |
|---|---|
| `src/backend/services/` | One Lambda entry point per function: `catalog`, `exceptions`, `publish` |
| `src/backend/controls_portal/domain` | Access table, records and publication rules; no AWS SDK |
| `src/backend/controls_portal/application` | Use cases and ports |
| `src/backend/controls_portal/adapters` | API and invocation handling; Identity Store, S3, DynamoDB and sample readers |
| `src/backend/controls_portal/config` | Composition, settings and logging |
| `src/frontend/` | Flutter web site |
| `templates/` | `app.yaml` (us-east-2) and `edge.yaml` (us-east-1) |
| `parameters/org.json` | Public parameter values |
| `schemas/`, `samples/` | Data contract (version 0.3) and fake data |
| `scripts/`, `tests/` | CI and deployment scripts, tests |

## Authorization

The page signs in with the authorization code flow and PKCE and calls the API with the ID token. API Gateway checks the
token. The function accepts only an ID token, takes the user name from it (without the `IdentityCenter_` prefix) and
looks it up, exactly, in the Identity Store. It reads the user status and the membership in the listed groups. Each
function keeps the decision for up to five minutes. If the lookup fails, the answer is 503 and nothing is cached.

ID and access tokens last 5 minutes, the refresh token 60 minutes.

## API

Two routes, `GET /api/catalog` and `GET /api/exceptions`, described in [openapi.yaml](openapi.yaml). Answers are JSON
with `cache-control: no-store`. The catalog is compressed with gzip; the exceptions are not. An error carries only a code
and a reference, which is the request ID.

## Configuration

Public values are in `parameters/org.json`:

| Parameter | Meaning |
|---|---|
| `SiteDomainName` | Own name of the portal; the API uses `api.` in front of it |
| `AddressStage` | `prepare`, `both` or `own`; see [Own address](runbook.md#own-address) |
| `DataMode` | `sample` or `real`, for every source |
| `ConnectedSources` | `none`, `hook`, `checkov` or `both`: the published documents read with real data; see [Real data](runbook.md#real-data-one-source-at-a-time) |
| `LoginDomainPrefix` | Prefix of the Cognito login domain |
| `BlockedCountries` | Countries that CloudFront blocks |
| `DownloadThresholdBytes` | Daily download volume that raises an alarm |

Private values come from secrets of the GitHub environment `infra`; the [Runbook](runbook.md#m5---github-settings) lists
them.

Environment variables of the functions, set by the template: `IDENTITY_STORE_ID`, `GROUP_IDS`, `DATA_MODE`,
`DATA_BUCKET` (real data; always for publication), `CONNECTED_SOURCES` (real data) and `EXCEPTIONS_TABLE` (real data,
once the hooks table is connected). `SAMPLES_DIR` (default `/opt`)
and `LOG_LEVEL` (default `INFO`) are optional. With a missing or wrong value the API functions answer 503.

The site reads `config.json` (`login_domain`, `client_id`, `data_mode`), written by the `apply` workflow. See
`src/frontend/config.example.json`.

## Data sources

| Data | Sample mode | Real mode |
|---|---|---|
| Catalog | Sample layer of the catalog function | Data bucket, published by each engine |
| Checkov exceptions | Sample layer of the exceptions function | Data bucket, published copy |
| Hook exceptions | Sample layer of the exceptions function | DynamoDB table of the hooks repository, read live |

Records with the same control ID are merged; the texts of the hooks win.

## Publication

Exists only with real data. A publisher invokes the publication function synchronously, at most 6 MB:

```json
{"kind": "catalog", "document": {"schema_version": "0.3", "source": "hook", "published_at": "<UTC>", "records": []}}
```

- `kind` is `catalog` or `exceptions`. Exceptions are published only by the source `checkov`. The formats are in
  `schemas/`.
- Invalid records are left out, and the answer gives their positions. A catalog with no valid record is rejected. An
  empty exceptions list is valid.
- A control ID used for two different controls rejects the publication.
- A rejection stores nothing and returns a function error: the publisher must check `FunctionError`.

Control IDs are `SC-<AWS|GCP>-<SERVICE>-NNN`; the cloud shown by the portal comes from that part. A control without a
Security Hub equivalent can give its own `severity`. Hooks exist only in AWS: a `SC-GCP-*` record with the hook engine is
left out.

The answer has `status`, `kind`, `source`, `records`, `records_left_out`, `left_out_positions` and `warnings`.

## Logs and alarms

Log groups keep 90 days. Function logs are JSON with a fixed set of fields. Each API read records the opaque user
identifier, the result and the reference. The API access log and the CloudFront access log record requests; the latter
leaves out query strings, cookies and referrer. Queries are in the [Runbook](runbook.md#audit-records).

| Alarm | Raised when |
|---|---|
| API failures | 3 or more 5xx answers in 5 minutes |
| API requests | More than 2,000 requests in one hour |
| Data source | A source does not answer |
| Downloads | More than `DownloadThresholdBytes` in 24 hours |
| Certificates | Site or API certificate expires in 30 days or less, and in 7 days or less |

Alarms notify by email through an alert topic in each Region. A monthly budget of 10 USD for the project sends notices
at 80 % and 100 %. The API stage limits requests to 5 per second, with a burst of 20.

## CI and deployment

| Workflow | Runs on | Does |
|---|---|---|
| `ci` | Pull requests and `main` | Lint, types, imports, tests, samples, frontend, templates, workflows |
| `infra-scan` | Pull requests and `main`; weekly only to report | Checkov with the organization rules; sends the findings of `main` to the findings tracker |
| `findings-report` | `main`, weekly and manual | gitleaks and pip-audit, sent to the findings tracker |
| `security-scan` | Pull requests, `main` and weekly | Template drift, `pip-audit`, Snyk, `gitleaks`, Dependabot coverage |
| `deploy` | `main`, or by hand | Builds and prepares the change sets; executes nothing |
| `apply` | By hand, with a plan | Executes the change sets, publishes the site, runs the smoke test |

The `ci` jobs run `scripts/ci_local.sh`, so the same checks run on a developer machine. AWS is reached with GitHub OIDC.
Backend coverage and the coverage of the site logic must be at least 85 %.
