"""The samples follow the schemas once resolved, and cover the cases the portal has to show."""

import json
from datetime import UTC, date, datetime, timedelta
from pathlib import Path
from typing import Any

import pytest
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parent.parent
NAMES = ("catalog-hook", "catalog-checkov", "exceptions-hook", "exceptions-checkov")


def read(folder: str, name: str) -> dict[str, Any]:
    path = ROOT / folder
    if folder == "samples":
        path /= name.split("-")[0]
    document: dict[str, Any] = json.loads((path / f"{name}.json").read_text(encoding="utf-8"))
    return document


def resolve(name: str, today: date) -> dict[str, Any]:
    """Turn the sample form into the published format."""
    document = read("samples", name)
    del document["sample"]
    for record in document["records"]:
        if "expires_in_days" in record:
            record["expires_on"] = (today + timedelta(days=record.pop("expires_in_days"))).isoformat()
    return document


@pytest.mark.parametrize("name", NAMES)
def test_sample_is_valid_and_its_mark_is_rejected(name: str) -> None:
    schema = read("schemas", f"{name.split('-')[0]}.schema")
    Draft202012Validator.check_schema(schema)
    validator = Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER)
    document = resolve(name, datetime.now(UTC).date())

    validator.validate(document)

    assert read("samples", name)["sample"] is True
    assert not validator.is_valid(document | {"sample": True})


def test_samples_cover_the_required_cases() -> None:
    today = datetime.now(UTC).date()
    hook, checkov, hook_exceptions, checkov_exceptions = (resolve(name, today)["records"] for name in NAMES)
    hook_ids = {record["id"] for record in hook}
    checkov_ids = {record["id"] for record in checkov}
    exceptions = hook_exceptions + checkov_exceptions
    days_left = [(date.fromisoformat(record["expires_on"]) - today).days for record in exceptions]

    assert hook_ids - checkov_ids, "hook only"
    assert checkov_ids - hook_ids, "Checkov only"
    assert hook_ids & checkov_ids, "both engines"
    assert any(record["security_hub"] is None for record in hook + checkov), "no Security Hub control"
    assert any("dev" in record["mode"] and "prod" not in record["mode"] for record in hook), "missing prod mode"
    assert any(len(record["examples"]) < 2 for record in hook + checkov), "missing example"
    assert any(record["scope"] == "stack" for record in hook_exceptions), "whole stack"
    assert any("resource" not in record for record in checkov_exceptions), "all resources"
    assert any(0 <= days <= 30 for days in days_left), "close to expiry"
    assert any(days < 0 for days in days_left), "expired"
    assert any(record["control_id"] not in hook_ids | checkov_ids for record in exceptions), "unknown control"
