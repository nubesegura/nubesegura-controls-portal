"""Both routes through their composition, with the samples."""

import importlib
import json
from datetime import date, timedelta
from typing import Any

import pytest
from conftest import SAMPLES, Directory, body, event

from controls_portal.adapters.inbound.api import App
from controls_portal.config.catalog import build_catalog
from controls_portal.config.security_exceptions import build_exceptions


@pytest.fixture
def directory() -> Directory:
    return Directory(ana=["SecOps"], rob=["Developer-DEV"], nil=[])


@pytest.fixture
def catalog(environ: dict[str, str], directory: Directory) -> App:
    return build_catalog(environ, directory)


@pytest.fixture
def exceptions(environ: dict[str, str], directory: Directory) -> App:
    return build_exceptions(environ | {"SAMPLES_DIR": str(SAMPLES / "exceptions")}, directory)


def logged(capsys: pytest.CaptureFixture[str]) -> list[dict[str, Any]]:
    return [json.loads(line) for line in capsys.readouterr().out.splitlines()]


def test_the_catalog_is_merged_and_always_gzip(catalog: App) -> None:
    response = catalog(event("rob") | {"headers": {"accept-encoding": "identity"}})
    payload = body(response)
    cards = {card["id"]: card for card in payload["controls"]}

    assert response["statusCode"] == 200
    assert response["headers"]["content-encoding"] == "gzip"
    assert response["headers"]["cache-control"] == "no-store"
    assert (payload["data_mode"], payload["can_view_exceptions"]) == ("sample", False)
    assert [source["status"] for source in payload["sources"]] == ["available", "available"]
    assert len(payload["controls"]) == len(cards) == 4
    assert cards["SC-AWS-S3-001"]["engines"] == ["hook", "checkov"]
    assert cards["SC-AWS-S3-001"]["coverage"] == {"cloudformation": True, "terraform": True}
    assert set(cards["SC-AWS-S3-001"]["examples"]) == {"cloudformation", "terraform"}
    assert body(catalog(event("ana")))["can_view_exceptions"] is True


def test_an_administrator_gets_the_exceptions_with_their_dates(
    exceptions: App, capsys: pytest.CaptureFixture[str]
) -> None:
    response = exceptions(event("ana"))
    payload = body(response)

    assert response["statusCode"] == 200
    assert response["isBase64Encoded"] is False
    assert "content-encoding" not in response["headers"]
    assert response["headers"]["cache-control"] == "no-store"
    assert len(payload["exceptions"]) == 6
    assert all("expires_on" in record and "expires_in_days" not in record for record in payload["exceptions"])
    assert [source["published_at"] for source in payload["sources"]] == [None, "2026-01-15T12:00:00Z"]
    rules = payload["registration"]
    assert date.fromisoformat(rules["last_date"]) - date.fromisoformat(rules["first_date"]) == timedelta(days=180)
    assert (rules["max_days"], rules["stack_controls"]) == (180, ["SC-AWS-TAG-001", "SC-AWS-TAG-002"])
    assert rules["engines"] == {"hook": "available", "checkov": "available"}
    [record] = logged(capsys)
    assert record.keys() == {"time", "level", "event", "route", "result", "sub", "reference"}
    assert (record["sub"], record["result"], record["reference"]) == ("sub-1", "ok", "ref-1")


def test_every_refusal_has_the_same_body_and_reads_no_data(
    environ: dict[str, str], directory: Directory, capsys: pytest.CaptureFixture[str]
) -> None:
    environ["SAMPLES_DIR"] = "/nowhere"
    catalog, exceptions = build_catalog(environ, directory), build_exceptions(environ, directory)
    refusals = [
        exceptions(event("rob")),
        exceptions(event("nil")),
        catalog(event("nil")),
        catalog(event("x", **{"cognito:username": "Other_ana"})),
    ]

    assert {response["statusCode"] for response in refusals} == {403}
    assert {response["body"] for response in refusals} == {'{"code":"forbidden","reference":"ref-1"}'}
    records = logged(capsys)
    assert [record["event"] for record in records] == ["access"] * 4
    assert {"route": "exceptions", "result": "forbidden", "sub": "sub-1"}.items() <= records[0].items()
    assert "rob" not in json.dumps(records)


@pytest.mark.parametrize("name", ["ana", "identitycenter_ana"])
def test_a_name_without_the_provider_prefix_is_never_looked_up(
    exceptions: App, directory: Directory, name: str
) -> None:
    response = exceptions(event(**{"cognito:username": name}))

    assert (response["statusCode"], directory.lookups) == (403, 0)


@pytest.mark.parametrize(
    "request_event",
    [event(**{"token_use": "access"}), {"requestContext": {"requestId": "ref-1"}}, {"body": "{}"}],
)
def test_a_request_without_a_verified_id_token_gets_401(exceptions: App, request_event: dict[str, Any]) -> None:
    response = exceptions(request_event)

    assert response["statusCode"] == 401
    assert body(response)["code"] == "unauthorized"


def test_the_identity_store_down_gives_503(exceptions: App, directory: Directory) -> None:
    directory.down = True
    response = exceptions(event("ana"))

    assert (response["statusCode"], response["isBase64Encoded"]) == (503, False)
    assert body(response) == {"code": "unavailable", "reference": "ref-1"}
    assert response["headers"]["cache-control"] == "no-store"


def test_an_unexpected_error_gives_500_without_details(
    exceptions: App, directory: Directory, capsys: pytest.CaptureFixture[str]
) -> None:
    del directory.users
    response = exceptions(event("ana"))

    assert body(response) == {"code": "error", "reference": "ref-1"}
    assert logged(capsys)[0]["error"] == "AttributeError"


def test_a_missing_source_is_named_and_bad_records_are_counted(
    environ: dict[str, str], directory: Directory, tmp_path: Any, capsys: pytest.CaptureFixture[str]
) -> None:
    document = json.loads((SAMPLES / "exceptions" / "exceptions-hook.json").read_text(encoding="utf-8"))
    document["records"][0]["expires_in_days"] = 10**12
    document["records"][1]["reason"] = ""
    (tmp_path / "exceptions-hook.json").write_text(json.dumps(document), encoding="utf-8")
    (tmp_path / "exceptions-checkov.json").write_bytes(b"\xff")
    environ["SAMPLES_DIR"] = str(tmp_path)

    payload = body(build_exceptions(environ, directory)(event("ana")))

    assert [(s["status"], s["records_left_out"]) for s in payload["sources"]] == [("available", 2), ("unavailable", 0)]
    assert len(payload["exceptions"]) == 1
    output = logged(capsys)
    assert {"event": "source_unavailable", "source": "checkov"}.items() <= output[-2].items()
    assert "Fake sample" not in json.dumps(output)


@pytest.mark.parametrize(
    ("name", "value"),
    [
        ("DATA_MODE", "live"),
        ("IDENTITY_STORE_ID", ""),
        ("GROUP_IDS", '{"SecOps": "id-SecOps"}'),
        ("GROUP_IDS", "not json"),
    ],
)
def test_a_wrong_configuration_fails_closed(
    environ: dict[str, str], directory: Directory, name: str, value: str
) -> None:
    response = build_exceptions(environ | {name: value}, directory)(event("ana"))

    assert response["statusCode"] == 503
    assert directory.lookups == 0


@pytest.mark.parametrize("service", ["catalog", "exceptions"])
def test_the_handler_without_configuration_answers_503(service: str, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("IDENTITY_STORE_ID", raising=False)
    handler = importlib.reload(importlib.import_module(f"services.{service}.handler"))

    assert handler.lambda_handler(event(), None)["statusCode"] == 503
