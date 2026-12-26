"""One source without the other (design 004, section 7): not connected is shown, and does not warn."""

import json
from typing import Any

import boto3
import pytest
from botocore.stub import Stubber
from conftest import Directory, body, event
from test_publish import Store, envelope, send
from test_real_sources import SCAN, TABLE
from test_register_api import REQUEST, logged, now, post

from controls_portal.application.ports.publication import StoredDocument
from controls_portal.config.catalog import build_catalog
from controls_portal.config.register import build_register
from controls_portal.config.security_exceptions import build_exceptions
from controls_portal.config.settings import load_settings
from controls_portal.domain.errors import StoreUnavailableError

VALUES = {"none": (), "hook": ("hook",), "checkov": ("checkov",), "both": ("hook", "checkov")}


class Down(Store):
    """A published store that does not answer, and notes what was asked of it."""

    def __init__(self) -> None:
        super().__init__()
        self.reads: list[str] = []

    def read(self, key: str) -> StoredDocument | None:
        self.reads.append(key)
        raise StoreUnavailableError("AccessDenied")


@pytest.fixture
def real(environ: dict[str, str]) -> dict[str, str]:
    return environ | {"DATA_MODE": "real", "DATA_BUCKET": "example-bucket"}


def statuses(answer: dict[str, Any]) -> dict[str, str]:
    return {item["source"]: item["status"] for item in answer["sources"]}


def reported(lines: list[dict[str, Any]], name: str) -> list[str]:
    return sorted(line["source"] for line in lines if line["event"] == name)


@pytest.mark.parametrize("value", VALUES)
def test_the_catalog_reads_only_the_connected_sources(
    real: dict[str, str], value: str, capsys: pytest.CaptureFixture[str]
) -> None:
    store = Store()
    for source in ("hook", "checkov"):
        send(store, "catalog", envelope("catalog", source))
    capsys.readouterr()
    app = build_catalog(real | {"CONNECTED_SOURCES": value}, Directory(ana=["Auditor"]), store)

    answer = body(app(event("ana")))

    connected = VALUES[value]
    assert statuses(answer) == {s: "available" if s in connected else "unavailable" for s in ("hook", "checkov")}
    assert bool(answer["controls"]) == bool(connected)
    lines = logged(capsys)
    assert reported(lines, "source_not_connected") == sorted({"hook", "checkov"} - set(connected))
    assert reported(lines, "source_unavailable") == []


@pytest.mark.parametrize("value", VALUES)
def test_a_connected_document_that_fails_still_warns(
    real: dict[str, str], value: str, capsys: pytest.CaptureFixture[str]
) -> None:
    store = Down()
    environ = real | {"CONNECTED_SOURCES": value}

    build_catalog(environ, Directory(ana=["SecOps"]), store)(event("ana"))
    catalog_lines = logged(capsys)
    reads = len(store.reads)
    answer = body(build_exceptions(environ, Directory(ana=["SecOps"]), store)(event("ana")))
    lines = logged(capsys)

    connected = VALUES[value]
    assert reported(catalog_lines, "source_unavailable") == sorted(connected)
    assert reads == len(connected)
    # Without the key of the hooks table there is no table, whatever the documents.
    assert statuses(answer) == {"hook": "unavailable", "checkov": "unavailable"} and answer["exceptions"] == []
    assert reported(lines, "source_unavailable") == [s for s in connected if s == "checkov"]
    assert "hook" in reported(lines, "source_not_connected")
    assert len(store.reads) - reads == int("checkov" in connected)


@pytest.mark.parametrize("value", ["none", "checkov"])
def test_the_hooks_table_is_connected_by_its_name_and_not_by_the_documents(
    real: dict[str, str], value: str, capsys: pytest.CaptureFixture[str]
) -> None:
    client = boto3.client("dynamodb", region_name="us-east-2")
    environ = real | {"CONNECTED_SOURCES": value, "EXCEPTIONS_TABLE": TABLE}
    app = build_exceptions(environ, Directory(ana=["SecOps"]), Down(), client)
    with Stubber(client) as stub:
        stub.add_response("scan", {"Items": []}, SCAN)
        read = body(app(event("ana")))
        stub.add_client_error("scan", "AccessDeniedException")
        capsys.readouterr()
        failed = body(app(event("ana")))

    assert (statuses(read)["hook"], statuses(failed)["hook"]) == ("available", "unavailable")
    assert "hook" in reported(logged(capsys), "source_unavailable")


@pytest.mark.parametrize("value", VALUES)
@pytest.mark.parametrize("engine", ["hook", "checkov"])
def test_the_registration_names_the_engine_that_is_not_connected(
    real: dict[str, str], value: str, engine: str, capsys: pytest.CaptureFixture[str]
) -> None:
    app = build_register(real | {"CONNECTED_SOURCES": value}, Directory(ana=["SecOps"]), now)

    response = app(post(REQUEST | {"engine": engine}))

    assert (response["statusCode"], body(response)) == (503, {"code": "unavailable", "reference": "ref-1"})
    lines = logged(capsys)
    connected = engine in VALUES[value]
    assert reported(lines, "source_not_connected") == ([] if connected else [engine])
    assert [line["event"] for line in lines if line["event"] == "registration_unavailable"] == (
        ["registration_unavailable"] if connected else []
    )
    assert reported(lines, "source_unavailable") == []


def test_an_engine_that_is_not_a_text_is_not_an_error_of_the_function(real: dict[str, str]) -> None:
    app = build_register(real | {"CONNECTED_SOURCES": "none"}, Directory(ana=["SecOps"]), now)

    response = app(post(json.dumps(REQUEST | {"engine": ["hook"]})))

    assert response["statusCode"] == 503


@pytest.mark.parametrize("value", [None, "", "hooks", "hook,checkov"])
@pytest.mark.parametrize("build", [build_catalog, build_exceptions, build_register])
def test_the_real_mode_needs_a_known_value(real: dict[str, str], build: Any, value: str | None) -> None:
    environ = real if value is None else real | {"CONNECTED_SOURCES": value}

    assert build(environ, Directory(ana=["SecOps"]))(event("ana"))["statusCode"] == 503


@pytest.mark.parametrize("value", ["none", "unknown"])
def test_the_sample_mode_ignores_the_parameter(environ: dict[str, str], value: str) -> None:
    app = build_register(environ | {"CONNECTED_SOURCES": value}, Directory(ana=["SecOps"]), now)

    assert body(app(post()))["result"] == "simulated"


def test_a_function_may_require_the_name_of_the_table(real: dict[str, str]) -> None:
    environ = real | {"CONNECTED_SOURCES": "none", "EXCEPTIONS_TABLE": TABLE}

    assert load_settings(environ, ("EXCEPTIONS_TABLE",)).exceptions_table == TABLE
