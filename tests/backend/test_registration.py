"""Rules of a registration against the shared cases, and the order of the use case."""

import json
from datetime import UTC, date, datetime
from pathlib import Path
from typing import Any

import pytest

from controls_portal.adapters.outbound.simulated_registration import NoAudit, SimulatedDestination
from controls_portal.application.ports.registration import Actor
from controls_portal.application.use_cases.load_source import LoadedSource, SourceState
from controls_portal.application.use_cases.read_catalog import Catalog
from controls_portal.application.use_cases.register import RegisterException
from controls_portal.domain.errors import (
    AuditUnavailableError,
    InvalidRegistrationError,
    RegistrationUnavailableError,
)
from controls_portal.domain.fields import MAX_DAYS_AHEAD, SCHEMA_VERSION
from controls_portal.domain.registration import STACK_CONTROLS, Registration, validate

CASES = json.loads((Path(__file__).resolve().parents[1] / "cases" / "registration.json").read_text(encoding="utf-8"))
CONTEXT = CASES["context"]
TODAY = date.fromisoformat(CONTEXT["today"])
CONTROLS = {control["id"]: control for control in CONTEXT["controls"]}


def request(case: dict[str, Any]) -> dict[str, Any]:
    body = CASES["bases"][case["base"]] | case.get("set", {})
    return {name: value for name, value in body.items() if name not in case.get("remove", [])}


def problems(body: dict[str, Any], today: date = TODAY, max_days: int = CONTEXT["max_days"]) -> set[tuple[str, str]]:
    try:
        validate(body, CONTROLS, today, max_days)
    except InvalidRegistrationError as error:
        return set(error.problems)
    return set()


def test_the_limit_is_tied_to_the_contract_version() -> None:
    # A new limit needs a new version of the shared contract.
    assert (SCHEMA_VERSION, MAX_DAYS_AHEAD) == ("0.3", 180)
    assert (CONTEXT["max_days"], tuple(CONTEXT["stack_controls"])) == (MAX_DAYS_AHEAD, STACK_CONTROLS)


@pytest.mark.parametrize("case", CASES["requests"], ids=lambda case: case["name"])
def test_each_shared_request(case: dict[str, Any]) -> None:
    body = request(case)
    expected = {(error["field"], error["problem"]) for error in case["errors"]}

    assert problems(body) == expected
    if not expected:
        registration = validate(body, CONTROLS, TODAY, MAX_DAYS_AHEAD)
        sent = body | case.get("normalized", {})
        kept = {name: getattr(registration, name) for name in ("engine", "control_id", "expires_on", "reason")}
        assert {**kept, **registration.target} == sent


@pytest.mark.parametrize("case", CASES["stack_names"], ids=lambda case: case["name"])
def test_each_shared_stack_name(case: dict[str, Any]) -> None:
    body = CASES["bases"]["hook_resource"] | {"stack_name": case["sent"]}

    if "problem" in case:
        assert problems(body) == {("stack_name", case["problem"])}
    else:
        assert validate(body, CONTROLS, TODAY, MAX_DAYS_AHEAD).target["stack_name"] == case["stored"]


@pytest.mark.parametrize("case", CASES["dates"], ids=lambda case: case["name"])
def test_each_shared_date(case: dict[str, Any]) -> None:
    body = CASES["bases"]["hook_resource"] | {"expires_on": case["value"]}
    expected = {("expires_on", case["problem"])} if "problem" in case else set()

    assert problems(body, date.fromisoformat(case["today"]), case["max_days"]) == expected


class Recorder:
    """Audit and destination that note the order of the calls."""

    def __init__(self, *, failing_intent: bool = False, failing_results: int = 0) -> None:
        self.calls: list[str] = []
        self.actors: list[Actor] = []
        self._failing_intent = failing_intent
        self._failing_results = failing_results

    def intent(self, registration: Registration, actor: Actor) -> None:
        if self._failing_intent:
            raise AuditUnavailableError("AccessDenied")
        self.calls.append("intent")
        self.actors.append(actor)

    def register(self, registration: Registration, actor: Actor) -> str:
        self.calls.append("register")
        return "registered"

    def result(self, registration: Registration, actor: Actor, result: str) -> None:
        self.calls.append(f"result {result}")
        if self._failing_results:
            self._failing_results -= 1
            raise AuditUnavailableError("Timeout")


def use_case(recorder: Recorder, *, unavailable: str = "") -> RegisterException:
    sources = [LoadedSource(SourceState(name, available=name != unavailable)) for name in ("hook", "checkov")]
    return RegisterException(
        lambda: Catalog(sources, list(CONTROLS.values())),
        {"hook": recorder, "checkov": recorder},
        recorder,
        lambda: datetime(2026, 12, 25, 23, 0, tzinfo=UTC),
        ("hook", "checkov"),
    )


BODY = CASES["bases"]["hook_resource"]


def test_the_audit_is_written_before_and_after_with_the_verified_creator() -> None:
    recorder = Recorder()

    done = use_case(recorder)(BODY, "sub-1", "ana@example.com", "ref-1")

    assert recorder.calls == ["intent", "register", "result registered"]
    assert (done.result, done.audit_complete) == ("registered", True)
    assert recorder.actors == [Actor("sub-1", "ana", "ref-1", datetime(2026, 12, 25, 23, 0, tzinfo=UTC))]


def test_without_the_first_audit_record_nothing_is_registered() -> None:
    recorder = Recorder(failing_intent=True)

    with pytest.raises(AuditUnavailableError):
        use_case(recorder)(BODY, "sub-1", "ana", "ref-1")

    assert recorder.calls == []


@pytest.mark.parametrize(("failures", "complete"), [(1, True), (2, False)])
def test_the_result_record_is_tried_twice_and_the_true_result_is_returned(failures: int, complete: bool) -> None:
    recorder = Recorder(failing_results=failures)

    done = use_case(recorder)(BODY, "sub-1", "ana", "ref-1")

    assert (done.result, done.audit_complete) == ("registered", complete)
    assert recorder.calls.count("result registered") == 2


@pytest.mark.parametrize(("body", "unavailable"), [(BODY, "hook"), (CASES["bases"]["checkov"], "checkov")])
def test_an_engine_without_catalog_accepts_nothing(body: dict[str, Any], unavailable: str) -> None:
    recorder = Recorder()

    with pytest.raises(RegistrationUnavailableError):
        use_case(recorder, unavailable=unavailable)(body, "sub-1", "ana", "ref-1")

    assert recorder.calls == []


@pytest.mark.parametrize("case", CASES["duplicates"], ids=lambda case: case["name"])
def test_a_simulation_does_not_check_duplicates(case: dict[str, Any]) -> None:
    destinations = {engine: SimulatedDestination() for engine in ("hook", "checkov")}
    sources = [LoadedSource(SourceState(name, available=True)) for name in destinations]
    register = RegisterException(
        lambda: Catalog(sources, list(CONTROLS.values())),
        destinations,
        NoAudit(),
        lambda: datetime(2026, 12, 25, tzinfo=UTC),
        destinations,
    )

    assert register(request(case), "sub-1", "ana", "ref-1").result == "simulated"
