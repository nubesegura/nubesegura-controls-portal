"""The domain checks agree with the published schemas, and the merge never mixes two controls."""

import copy
import json
from collections.abc import Callable
from datetime import date
from pathlib import Path
from typing import Any

import pytest
from conftest import SAMPLES
from jsonschema import Draft202012Validator

from controls_portal.adapters.outbound.sample_documents import SampleDocument
from controls_portal.adapters.outbound.sample_exceptions import SampleExceptions
from controls_portal.application.use_cases.read_catalog import ReadCatalog
from controls_portal.domain.catalog import catalog_problem
from controls_portal.domain.security_exceptions import exception_problem

SCHEMAS = Path(__file__).resolve().parents[2] / "schemas"


def records(name: str) -> list[dict[str, Any]]:
    path = SAMPLES / name.split("-")[0] / f"{name}.json"
    source = name.split("-")[1]
    reader = SampleDocument(source, path)
    if name.startswith("exceptions"):
        reader = SampleExceptions(source, path, lambda: date(2026, 1, 1))
    document: Any = reader.read()
    found: list[dict[str, Any]] = document["records"]
    return found


def variants(record: dict[str, Any]) -> list[dict[str, Any]]:
    """The record itself, and a copy with each field, at any depth, removed, emptied or mistyped."""
    found = [record, record | {"extra": "x"}]
    for key, value in record.items():
        found.append({name: item for name, item in record.items() if name != key})
        wrong: list[Any] = ["", "nope", 7, None, [], {}, [value, value]]
        found.extend(record | {key: bad} for bad in wrong)
        if isinstance(value, dict):
            found.extend(record | {key: inner} for inner in variants(value))
    return copy.deepcopy(found)


@pytest.mark.parametrize(
    ("name", "kind", "check"),
    [
        ("catalog-hook", "record", catalog_problem),
        ("catalog-checkov", "record", catalog_problem),
        ("exceptions-hook", "hook_record", exception_problem),
        ("exceptions-checkov", "checkov_record", exception_problem),
    ],
)
def test_the_checks_agree_with_the_schema(name: str, kind: str, check: Callable[[object, str], str | None]) -> None:
    schema = json.loads((SCHEMAS / f"{name.split('-')[0]}.schema.json").read_text(encoding="utf-8"))
    validator = Draft202012Validator(
        {"$defs": schema["$defs"], "$ref": f"#/$defs/{kind}"}, format_checker=Draft202012Validator.FORMAT_CHECKER
    )
    source = name.split("-")[1]
    for record in records(name):
        for variant in variants(record):
            # Which source a record belongs to is a rule of the envelope, not of the record schema.
            if kind == "record" and source not in str(variant.get("engines")):
                continue
            assert (check(variant, source) is None) == validator.is_valid(variant), variant


class Fixed:
    def __init__(self, source: str, items: list[Any], version: str = "0.3") -> None:
        self.source = source
        self.document = {
            "schema_version": version,
            "source": source,
            "published_at": "2026-01-15T12:00:00Z",
            "records": items,
        }

    def read(self) -> object:
        return self.document


@pytest.mark.parametrize(
    "change",
    [
        {"security_hub": {"control": "S3.99", "severity": "LOW"}},
        {"resources": {"cloudformation": {"type": "AWS::X::Y", "logical_id": "A", "required_properties": []}}},
    ],
)
def test_one_id_for_two_controls_keeps_the_first_and_counts_the_other(change: dict[str, Any]) -> None:
    hook = records("catalog-hook")[2]
    other = records("catalog-checkov")[0] | change

    catalog = ReadCatalog([Fixed("hook", [hook]), Fixed("checkov", [other, other])])()

    assert catalog.controls == [hook]
    assert [item.state.records_left_out for item in catalog.sources] == [0, 2]


def test_an_unknown_version_or_envelope_is_never_shown() -> None:
    old = Fixed("hook", records("catalog-hook"), version="9.9")
    foreign = Fixed("checkov", [])
    foreign.document["source"] = "hook"
    extra = Fixed("checkov", [])
    extra.document["note"] = "x"
    old_and_empty = Fixed("checkov", [], version="9.9")

    catalog = ReadCatalog([old, foreign, extra, old_and_empty])()

    assert catalog.controls == []
    assert [(item.state.available, item.state.records_left_out) for item in catalog.sources] == [(True, 3)] + [
        (False, 0)
    ] * 3
