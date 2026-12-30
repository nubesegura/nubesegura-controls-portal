# nubesegura-controls-portal

A read-only web portal, behind login, that shows the security controls of the organization: a catalog of controls
for every allowed group, and the exceptions to those controls for administrators only. Authorization is enforced on the
server.

**Status:** set to real data, with no source connected yet. The portal is moving to its own address in
[steps](docs/runbook.md#own-address) and answers on the CloudFront address until then. Real data is not loaded.

## Documentation

| Document | Content |
|---|---|
| [Functional](docs/functional.md) | Who sees what, and what the screens do |
| [Technical](docs/technical.md) | Code, configuration, data publication, logs, alarms, CI and deployment |
| [Architecture](docs/architecture.md) | Flow, decisions, resource inventory and data |
| [API](docs/openapi.yaml) | The two routes, their answers and errors (OpenAPI) |
| [Runbook](docs/runbook.md) | Manual steps, deployment, own address, rollback and rebuild |
| [Decisions](docs/adr/) | Architecture decision records |

## Stack

Flutter web, Python 3.14 on AWS Lambda, Amazon API Gateway, Amazon Cognito with IAM Identity Center, Amazon CloudFront
and Amazon S3, deployed with AWS SAM from GitHub Actions.

## Local checks

On Linux, with Python 3.14 and Flutter 3.50.1:

```bash
python3.14 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
bash scripts/ci_local.sh            # every job
bash scripts/ci_local.sh lint       # one job: lint types imports test samples frontend iac workflows
```

## Branches

Work happens in short `feature/*` branches that merge into `main`. `main` is the only deployed branch.

This repository is public and holds only fake data (see [samples](samples/README.md)).
