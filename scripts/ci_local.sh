#!/usr/bin/env bash
# The checks of the CI. Usage: bash scripts/ci_local.sh [job]; without a job, all of them.
# Jobs: lint types imports test samples frontend iac workflows. "versions" prints the toolchain versions.
# "package" builds what the deploy workflow publishes into dist/; it is not one of the checks.
# Python tools are pinned in requirements-dev.txt; a local .venv is used when it exists. The deploy workflow installs
# from the hash locks instead: .github/deploy/requirements.txt (tools) and src/backend/requirements.txt (functions).
set -euo pipefail

readonly PYTHON_VERSION="3.14"
readonly FLUTTER_VERSION="3.50.1"
readonly JOBS=(lint types imports test samples frontend iac workflows)
readonly PACKAGE_DIR="src/backend/controls_portal"
readonly FRONTEND_DIR="src/frontend"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ -d .venv/bin ]]; then
  PATH="$PWD/.venv/bin:$PATH"
fi
export SAM_CLI_TELEMETRY=0

skip() {
  echo "skipped: $1 does not exist yet"
}

job_versions() {
  echo "python-version=$PYTHON_VERSION"
  echo "flutter-version=$FLUTTER_VERSION"
}

job_lint() {
  ruff check .
  ruff format --check .
}

job_types() {
  if [[ ! -d $PACKAGE_DIR ]]; then
    skip "$PACKAGE_DIR"
    return
  fi
  mypy
}

job_imports() {
  if [[ ! -d $PACKAGE_DIR ]]; then
    skip "$PACKAGE_DIR"
    return
  fi
  PYTHONPATH=src/backend lint-imports
}

job_test() {
  if [[ ! -d $PACKAGE_DIR ]]; then
    skip "$PACKAGE_DIR"
    return
  fi
  timeout 600 python -m pytest -q --cov --cov-report=term
}

job_samples() {
  timeout 300 python -m pytest -q tests/test_samples.py
}

require_flutter() {
  if [[ $(flutter --version 2>/dev/null) != "Flutter $FLUTTER_VERSION "* ]]; then
    echo "error: Flutter $FLUTTER_VERSION is required" >&2
    return 1
  fi
}

# Only what needs a build: the backend with its dependencies and the web build. Templates, parameters and samples come
# from the checkout of the job that deploys. It runs without AWS access or secrets.
job_package() {
  require_flutter
  rm -rf dist
  (
    cd "$FRONTEND_DIR"
    flutter pub get --enforce-lockfile
    flutter build web --release --no-web-resources-cdn
  )
  # The pip that sam build runs takes the hashes from src/backend/requirements.txt. These two also cover its second
  # download, by name and version, of a package without a usable wheel: it is refused and the build fails.
  PIP_REQUIRE_HASHES=1 PIP_ONLY_BINARY=:all: \
    sam build --template-file templates/app.yaml --build-dir .aws-sam/build-app
  mkdir -p dist/src dist/site
  cp -r .aws-sam/build-app/CatalogFunction dist/src/backend
  cp -r "$FRONTEND_DIR/build/web/." dist/site/
}

job_frontend() {
  if [[ ! -f $FRONTEND_DIR/pubspec.yaml ]]; then
    skip "$FRONTEND_DIR"
    return
  fi
  require_flutter
  (
    cd "$FRONTEND_DIR"
    flutter pub get --enforce-lockfile
    flutter analyze
    dart format --output=none --set-exit-if-changed .
    timeout 900 flutter test --coverage
    # At least 85 % of the logic of the site (constitution 6).
    awk -F: '/^SF:/{logic = $2 ~ /^lib\/(api|config|session)\//} logic && /^LF:/{all += $2} logic && /^LH:/{hit += $2}
      END {share = all ? 100 * hit / all : 0; printf "logic coverage: %.1f %%\n", share; exit share < 85}' coverage/lcov.info
    flutter build web --release --no-web-resources-cdn
  )
}

job_iac() {
  local template region
  for template in templates/*.yaml; do
    region="us-east-2"
    if [[ $template == templates/edge.yaml ]]; then
      region="us-east-1"
    fi
    cfn-lint --regions "$region" --template "$template"
    sam validate --lint --region "$region" --template-file "$template"
  done
}

job_workflows() {
  actionlint
  shellcheck scripts/*.sh
}

if (($# > 1)); then
  echo "usage: $0 [job]" >&2
  exit 2
fi
if (($# == 1)); then
  if [[ " ${JOBS[*]} versions package " != *" $1 "* ]]; then
    echo "error: unknown job '$1' (jobs: ${JOBS[*]})" >&2
    exit 2
  fi
  "job_$1"
else
  for job in "${JOBS[@]}"; do
    echo "== $job"
    "job_$job"
  done
fi
