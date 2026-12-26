"""`POST /api/exception-registrations` through its composition, with the sample catalog."""

import base64
import importlib
import json
from collections.abc import Sequence
from datetime import UTC, datetime
from typing import Any

import pytest
from conftest import SAMPLES, Directory, body, event

from controls_portal.adapters.inbound.api import App
from controls_portal.application.ports.identity import DirectoryUser
from controls_portal.config.register import build_register
from controls_portal.config.security_exceptions import build_exceptions
from controls_portal.domain.access import LISTED_GROUPS
from controls_portal.domain.errors import AuditUnavailableError

REQUEST = {
    "engine": "hook",
    "control_id": "SC-AWS-LAMBDA-002",
    "expires_on": "2027-01-25",
    "reason": "Accepted while secret-reason is fixed",
    "account_id": "111111111111",
    "region": "us-east-2",
    "stack_name": "secret-stack",
    "logical_id": "SecretFunction",
}


def now() -> datetime:
    return datetime(2026, 12, 25, 23, 59, tzinfo=UTC)


def post(payload: object = None, user: str = "ana", **headers: str) -> dict[str, Any]:
    text = payload if isinstance(payload, str) else json.dumps(REQUEST if payload is None else payload)
    sent = {"content-type": "application/json", "authorization": "secret-token"} | headers
    return event(user) | {"headers": sent, "body": text, "isBase64Encoded": False}


@pytest.fixture
def directory() -> Directory:
    return Directory(ana=["SecOps"])


@pytest.fixture
def register(environ: dict[str, str], directory: Directory) -> App:
    return build_register(environ, directory, now)


def logged(capsys: pytest.CaptureFixture[str]) -> list[dict[str, Any]]:
    return [json.loads(line) for line in capsys.readouterr().out.splitlines()]


def test_a_sample_registration_is_only_simulated(register: App, capsys: pytest.CaptureFixture[str]) -> None:
    response = register(post(**{"content-type": "Application/JSON; charset=utf-8"}))

    assert response["statusCode"] == 200
    assert response["headers"]["cache-control"] == "no-store"
    assert body(response) == {
        "result": "simulated",
        "engine": "hook",
        "control_id": "SC-AWS-LAMBDA-002",
        "expires_on": "2027-01-25",
        "reference": "ref-1",
    }
    [record] = logged(capsys)
    assert record.keys() == {"time", "level", "event", "route", "result", "sub", "reference"}
    assert (record["route"], record["result"]) == ("register", "simulated")


@pytest.mark.parametrize("group", [name for name in LISTED_GROUPS if name != "SecOps"] + ["Unlisted"])
def test_every_other_group_is_refused_like_in_the_other_routes(
    environ: dict[str, str], directory: Directory, group: str
) -> None:
    directory.users["ana"] = [group]
    samples = environ | {"SAMPLES_DIR": str(SAMPLES / "exceptions")}

    response = build_register(environ, directory, now)(post("not even JSON"))

    assert response == build_exceptions(samples, directory)(event("ana"))
    assert response["statusCode"] == 403


class ReadThenRegister(Directory):
    def __init__(self) -> None:
        super().__init__(ana=["SecOps"])

    def find_user(self, user_name: str, group_ids: Sequence[str]) -> DirectoryUser | None:
        found = super().find_user(user_name, group_ids)
        self.users["ana"] = []
        return found


def test_no_stored_decision_lets_a_removed_user_register(environ: dict[str, str]) -> None:
    register = build_register(environ, ReadThenRegister(), now)

    assert [register(post())["statusCode"] for _ in range(2)] == [200, 403]


def test_the_group_lookup_has_four_seconds(environ: dict[str, str], monkeypatch: pytest.MonkeyPatch) -> None:
    built: list[float] = []

    class Spy(Directory):
        def __init__(self, client: object, store: str, *, budget: float) -> None:
            super().__init__()
            built.append(budget)

    monkeypatch.setattr("controls_portal.config.common.IdentityStoreDirectory", Spy)
    monkeypatch.setattr("controls_portal.config.common.create_client", object)

    build_register(environ)

    assert built == [4.0]


@pytest.mark.parametrize(
    ("claims", "down", "status"), [({"token_use": "access"}, False, 401), ({}, True, 503)], ids=["token", "directory"]
)
def test_no_identity_or_no_directory_stores_nothing(
    register: App, directory: Directory, claims: dict[str, str], down: bool, status: int
) -> None:
    directory.down = down

    response = register(post() | {"requestContext": event(**claims)["requestContext"]})

    assert (response["statusCode"], body(response)["reference"]) == (status, "ref-1")


@pytest.mark.parametrize(
    ("expires_on", "problem"),
    [
        ("2026-12-24", "before_first_date"),
        ("2026-12-25", None),
        ("2027-06-23", None),
        ("2027-06-24", "after_last_date"),
    ],
    ids=["yesterday", "today", "180 days", "181 days"],
)
def test_the_route_applies_the_limit_from_the_day_of_the_server(
    register: App, expires_on: str, problem: str | None
) -> None:
    response = register(post(REQUEST | {"expires_on": expires_on}))

    assert response["statusCode"] == (200 if problem is None else 400)
    assert body(response).get("errors") == (None if problem is None else [{"field": "expires_on", "problem": problem}])


class ResultNeverWritten:
    def intent(self, *_: object) -> None:
        return None

    def result(self, *_: object) -> None:
        raise AuditUnavailableError("Timeout")


def test_a_result_that_cannot_be_audited_is_answered_and_logged_as_an_error(
    environ: dict[str, str], directory: Directory, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.setattr("controls_portal.config.register.NoAudit", ResultNeverWritten)

    response = build_register(environ, directory, now)(post())

    assert (response["statusCode"], body(response)["result"]) == (200, "simulated")
    # The failure alarm reads this event.
    [failure] = [line for line in logged(capsys) if line["event"] == "audit_failed"]
    assert (failure["level"], failure["reference"]) == ("ERROR", "ref-1")


@pytest.mark.parametrize(
    ("groups", "disabled", "status"),
    [(["SecOps"], True, 403), (["Auditor", "SecOps"], False, 200), (["Auditor", "FinOps"], False, 403)],
    ids=["disabled", "administrator among others", "several readers"],
)
def test_a_disabled_user_and_several_groups(
    register: App, directory: Directory, groups: list[str], disabled: bool, status: int
) -> None:
    directory.users["ana"] = groups
    directory.disabled = {"ana"} if disabled else set()

    assert register(post())["statusCode"] == status


def test_the_size_limit_counts_the_decoded_bytes(register: App) -> None:
    text = json.dumps(REQUEST)

    def send(size: int) -> Any:
        padded = (text + " " * (size - len(text))).encode()
        return register(post(base64.b64encode(padded).decode()) | {"isBase64Encoded": True})

    assert send(8192)["statusCode"] == 200
    too_large = send(8193)
    assert (too_large["statusCode"], body(too_large)) == (413, {"code": "too_large", "reference": "ref-1"})


@pytest.mark.parametrize(
    "request_event",
    [
        post("{"),
        post("[]"),
        post("[" * 8000),
        post(**{"content-type": "text/plain"}),
        post() | {"headers": {}},
        post("@@@") | {"isBase64Encoded": True},
        {name: value for name, value in post().items() if name != "body"},
    ],
    ids=["broken", "not an object", "deep", "other type", "no type", "bad base64", "no body"],
)
def test_a_body_that_is_not_a_json_object(register: App, request_event: dict[str, Any]) -> None:
    response = register(request_event)

    assert response["statusCode"] == 400
    assert body(response) == {
        "code": "invalid_request",
        "reference": "ref-1",
        "errors": [{"field": "body", "problem": "invalid_json"}],
    }


def test_the_problems_are_listed_without_any_value(register: App) -> None:
    sent = REQUEST | {"created_by": "secret-user", "account_id": "secret", "control_id": "SC-AWS-SQS-999"}

    response = register(post(sent))

    assert response["statusCode"] == 400
    assert "secret" not in response["body"]
    assert {(error["field"], error["problem"]) for error in body(response)["errors"]} == {
        ("body", "unknown_field"),
        ("account_id", "format"),
        ("control_id", "not_in_catalog"),
    }


def test_logs_never_hold_the_content_the_name_or_the_token(
    register: App, directory: Directory, capsys: pytest.CaptureFixture[str]
) -> None:
    register(post())
    register(post(REQUEST | {"reason": "secret\nreason"}))
    register(post(user="secret-reader"))
    del directory.users
    failed = register(post())
    output = capsys.readouterr().out

    assert body(failed) == {"code": "error", "reference": "ref-1"}
    assert [json.loads(line)["result"] for line in output.splitlines() if '"access"' in line] == [
        "simulated",
        "invalid_request",
        "forbidden",
        "error",
    ]
    for hidden in ("secret", "Secret", "111111111111", "SC-AWS", "ana"):
        assert hidden not in output


def test_a_catalog_that_cannot_be_read_gives_503(
    environ: dict[str, str], directory: Directory, capsys: pytest.CaptureFixture[str]
) -> None:
    response = build_register(environ | {"SAMPLES_DIR": "/nowhere"}, directory, now)(post())

    assert (response["statusCode"], body(response)) == (503, {"code": "unavailable", "reference": "ref-1"})
    assert {"event": "source_unavailable", "source": "hook"}.items() <= logged(capsys)[0].items()


def test_real_mode_accepts_no_registration_yet(environ: dict[str, str], directory: Directory) -> None:
    real = environ | {"DATA_MODE": "real", "DATA_BUCKET": "example-bucket", "CONNECTED_SOURCES": "both"}

    response = build_register(real, directory, now)(post())

    assert (response["statusCode"], body(response)["code"]) == (503, "unavailable")


def test_the_handler_without_configuration_answers_503(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("IDENTITY_STORE_ID", raising=False)
    handler = importlib.reload(importlib.import_module("services.register.handler"))

    assert handler.lambda_handler(post(), None)["statusCode"] == 503
