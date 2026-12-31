"""Google Cloud controls: their IDs, the own severity and a conforming example without a resource type."""

import json
from datetime import date
from pathlib import Path
from typing import Any

import pytest
from conftest import SAMPLES
from jsonschema import Draft202012Validator

from controls_portal.adapters.outbound.sample_documents import SampleDocument
from controls_portal.application.use_cases.read_catalog import ReadCatalog
from controls_portal.domain.catalog import catalog_problem
from controls_portal.domain.errors import InvalidRegistrationError
from controls_portal.domain.fields import is_control_id
from controls_portal.domain.publication import record_problems
from controls_portal.domain.registration import validate

ROOT = Path(__file__).resolve().parents[2]


def defs(name: str, kind: str) -> Draft202012Validator:
    schema = json.loads((ROOT / "schemas" / f"{name}.schema.json").read_text(encoding="utf-8"))
    return Draft202012Validator({"$defs": schema["$defs"], "$ref": f"#/$defs/{kind}"})


def google_record(**changes: Any) -> dict[str, Any]:
    """A Google Cloud control as the publisher builds it; its conforming example has another resource type."""
    record: dict[str, Any] = {
        "schema_version": "0.3",
        "id": "SC-GCP-DEMO-001",
        "title": "Example control one",
        "description": "Example description.",
        "prevents": "Example risk.",
        "engines": ["checkov"],
        "environments": ["dev", "prod"],
        "regions": [],
        "security_hub": None,
        "severity": "LOW",
        "coverage": {"cloudformation": False, "terraform": True},
        "resources": {
            "terraform": {"type": "google_example_resource", "logical_id": "example", "required_properties": []}
        },
        "examples": {
            "terraform": {
                "compliant": 'resource "google_example_other" "example" {}',
                "non_compliant": 'resource "google_example_resource" "example" {}',
            }
        },
    }
    return record | changes


@pytest.mark.parametrize(
    ("control_id", "accepted"),
    [
        ("SC-AWS-S3-001", True),
        ("SC-GCP-DEMO-003", True),
        ("SC-AZ-STG-001", False),
        ("SC-GCPX-DEMO-003", False),
        ("XSC-GCP-DEMO-003", False),
    ],
)
def test_aws_and_google_ids_are_the_only_ones_accepted(control_id: str, accepted: bool) -> None:
    records = json.loads((ROOT / "schemas" / "exceptions.schema.json").read_text(encoding="utf-8"))["$defs"]

    assert is_control_id(control_id) is accepted
    assert defs("catalog", "record").is_valid(google_record(id=control_id)) is accepted
    for kind in ("hook_record", "checkov_record"):
        control = records[kind]["properties"]["control_id"]
        assert Draft202012Validator(control).is_valid(control_id) is accepted, kind


@pytest.mark.parametrize(
    ("severity", "accepted"), [("LOW", True), ("CRITICAL", True), ("low", False), ("SEVERE", False), (None, False)]
)
def test_the_own_severity_takes_the_known_values_only(severity: object, accepted: bool) -> None:
    record = google_record(severity=severity)

    assert (catalog_problem(record, "checkov") is None) is accepted
    assert defs("catalog", "record").is_valid(record) is accepted


class Fixed:
    def __init__(self, source: str, items: list[Any]) -> None:
        self.source = source
        self.document = {
            "schema_version": "0.3",
            "source": source,
            "published_at": "2026-01-15T12:00:00Z",
            "records": items,
        }

    def read(self) -> object:
        return self.document


def test_google_controls_join_the_present_catalog_without_changing_it() -> None:
    present: Any = SampleDocument("checkov", SAMPLES / "catalog" / "catalog-checkov.json").read()
    before = ReadCatalog([Fixed("checkov", present["records"])])().controls

    after = ReadCatalog([Fixed("checkov", [*present["records"], google_record()])])()

    assert after.controls == [*before, google_record()]
    assert [item.state.records_left_out for item in after.sources] == [0]
    assert not any("severity" in control for control in before)


@pytest.mark.parametrize(("source", "engines"), [("hook", ["hook"]), ("checkov", ["checkov", "hook"])])
def test_a_google_record_with_the_hook_engine_is_left_out_alone(source: str, engines: list[str]) -> None:
    refused = google_record(engines=engines)
    kept = google_record(id="SC-AWS-S3-009", engines=[source])

    assert record_problems("catalog", source, [refused, kept]) == {1: "invalid field: engines"}
    catalog = ReadCatalog([Fixed(source, [refused, kept])])()
    assert catalog.controls == [kept]
    assert [item.state.records_left_out for item in catalog.sources] == [1]


def test_a_hook_exception_of_a_google_control_is_not_accepted() -> None:
    # Even if such a record reached the registration.
    controls = {"SC-GCP-DEMO-001": google_record(engines=["hook", "checkov"], regions=["us-east-2"])}
    body = {"engine": "hook", "control_id": "SC-GCP-DEMO-001"}

    with pytest.raises(InvalidRegistrationError) as raised:
        validate(body, controls, date(2026, 1, 1), 180)

    assert ("engine", "not_in_control") in raised.value.problems
