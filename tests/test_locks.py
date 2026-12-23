"""The hash locks of the deployment and the pins that they come from give the same versions."""

import re
from pathlib import Path

import pytest

ROOT = Path(__file__).parents[1]
BACKEND = "src/backend/requirements"
DEPLOY = ".github/deploy/requirements"


def pins(path: str) -> dict[str, str]:
    text = (ROOT / path).read_text(encoding="utf-8")
    return dict(re.findall(r"^([A-Za-z0-9._-]+)==([^\s\\;]+)", text, re.MULTILINE))


def test_the_backend_lock_holds_exactly_its_pins_and_takes_only_wheels() -> None:
    assert pins(f"{BACKEND}.txt") == pins(f"{BACKEND}.in")
    # sam build reads the lock alone, so the option has to be inside it.
    assert "\n--only-binary :all:\n" in (ROOT / f"{BACKEND}.txt").read_text(encoding="utf-8")


@pytest.mark.parametrize("lock", [f"{BACKEND}.txt", f"{DEPLOY}.txt"])
def test_every_locked_package_has_a_hash(lock: str) -> None:
    entries = re.split(r"^(?=[A-Za-z0-9])", (ROOT / lock).read_text(encoding="utf-8"), flags=re.MULTILINE)[1:]

    assert len(entries) == len(pins(lock)) > 0
    assert all("--hash=sha256:" in entry for entry in entries)


def test_the_deploy_tools_and_the_development_pins_agree() -> None:
    lock = pins(f"{DEPLOY}.txt")
    development = pins("requirements-dev.txt")

    assert pins(f"{DEPLOY}.in").items() <= lock.items()
    assert pins(f"{DEPLOY}.in")["aws-sam-cli"] == development["aws-sam-cli"]
    # The coupled versions: cfn-lint follows aws-sam-cli, and both the CLI and the functions use one boto3.
    assert lock["cfn-lint"] == development["cfn-lint"]
    assert lock["boto3"] == pins(f"{BACKEND}.txt")["boto3"]


def test_the_installs_and_sam_build_keep_the_hash_options() -> None:
    script = (ROOT / "scripts/ci_local.sh").read_text(encoding="utf-8")
    workflow = (ROOT / ".github/workflows/deploy.yml").read_text(encoding="utf-8")
    installs = [line for line in workflow.splitlines() if "pip install" in line]

    assert re.search(r"^ *PIP_REQUIRE_HASHES=1 PIP_ONLY_BINARY=:all: \\\n +sam build ", script, re.MULTILINE)
    assert len(installs) == 2
    # apply installs nothing: it uses the aws CLI of the runner.
    assert "pip install" not in (ROOT / ".github/workflows/apply.yml").read_text(encoding="utf-8")
    assert all("--require-hashes --only-binary :all:" in line for line in installs)
