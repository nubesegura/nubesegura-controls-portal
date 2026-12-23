# nubesegura-controls-portal

A read-only web portal, behind login, that shows the security controls of the organization: a catalog of controls
for every allowed group, and the active exceptions for administrators only. Authorization is enforced on the server.

**Status:** in construction. Nothing is deployed yet.

## Local checks

On Linux, with Python 3.14 (and Flutter 3.50.1 once the site exists):

```bash
python3.14 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
bash scripts/ci_local.sh            # every job
bash scripts/ci_local.sh lint       # one job: lint types imports test samples frontend iac workflows
```

This repository is public and holds only fake data (see [samples](samples/README.md)).
