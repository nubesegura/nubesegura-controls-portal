"""Rules of a request to register one exception, of one engine."""

import re
import unicodedata
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any

from controls_portal.domain import fields as f
from controls_portal.domain.errors import InvalidRegistrationError

ENGINES = ("hook", "checkov")
# Controls evaluated per stack: their hook exceptions have no logical ID.
STACK_CONTROLS = ("SC-AWS-TAG-001", "SC-AWS-TAG-002")
REASON_MIN = 10
REASON_MAX = 500

_COMMON_FIELDS = ("engine", "control_id", "expires_on", "reason")
_TARGET_FIELDS = {
    "hook": ("account_id", "region", "stack_name", "logical_id"),
    "checkov": ("repo", "branch", "resource"),
}
_ALL_FIELDS = frozenset(_COMMON_FIELDS) | frozenset(name for names in _TARGET_FIELDS.values() for name in names)

_STACK_SET_INSTANCE = re.compile(r"(StackSet-.+)-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
_is_account = f.matching(r"\d{12}")
_is_stack_name = f.matching(r"[A-Za-z][A-Za-z0-9-]{0,127}")
_is_logical_id = f.matching(r"[A-Za-z0-9]{1,255}")
# Owner and name, neither of them `.` or `..`.
_is_repo = f.matching(r"(?!\.\.?/)[A-Za-z0-9_.-]{1,100}/(?!\.\.?$)[A-Za-z0-9_.-]{1,100}")
_is_branch = f.matching(r"\*|[A-Za-z0-9._/@+#-]{1,255}")
_is_resource = f.matching(r"(?! *$)[\x20-\x7e]{1,512}")

_LINE_BREAKS = frozenset("\n\v\f\r\x85\u2028\u2029")
_JOINER = "\u200d"
_HIDDEN_CATEGORIES = ("Cc", "Cf", "Cs")
# A text can be read when it has a letter, a number, a punctuation mark or a symbol, other than these blank ones.
_VISIBLE_CATEGORIES = ("L", "N", "P", "S")
_BLANK_CHARACTERS = frozenset("\u115f\u1160\u2800\u3164\uffa0")


@dataclass(frozen=True)
class Registration:
    engine: str
    control_id: str
    expires_on: str
    reason: str
    # The fields of the engine that say what the exception covers.
    target: Mapping[str, str]


def creator_of(user_name: str) -> str:
    """The user name without its domain."""
    return user_name.partition("@")[0]


def accepting_engines(data_mode: str) -> tuple[str, ...]:
    """The engines that take a registration, which in the sample mode is a simulation."""
    # With real data there is no destination for either of them yet.
    return ENGINES if data_mode == "sample" else ()


def registration_rules(today: date, data_mode: str) -> dict[str, Any]:
    """What a form needs to offer only what can be registered."""
    accepting = accepting_engines(data_mode)
    return {
        "first_date": today.isoformat(),
        "last_date": (today + timedelta(days=f.MAX_DAYS_AHEAD)).isoformat(),
        "max_days": f.MAX_DAYS_AHEAD,
        "stack_controls": list(STACK_CONTROLS),
        "engines": {engine: "available" if engine in accepting else "unavailable" for engine in ENGINES},
    }


def _text_problem(value: object) -> str | None:
    """What is wrong with a value before looking at its form."""
    if value == "":
        return "required"
    return None if isinstance(value, str) else "format"


def _scope_problem(value: object, is_form: f.Check) -> str | None:
    """A value that names what is covered: no wildcard, then its own form."""
    if problem := _text_problem(value):
        return problem
    if isinstance(value, str) and ("*" in value or "?" in value):
        return "wildcard"
    return None if is_form(value) else "format"


def _trimmed(text: str) -> str:
    def blank(char: str) -> bool:
        return char in "\t\n\r" or unicodedata.category(char) == "Zs"

    start, end = 0, len(text)
    while start < end and blank(text[start]):
        start += 1
    while end > start and blank(text[end - 1]):
        end -= 1
    return text[start:end]


def _is_hidden(char: str) -> bool:
    code = ord(char)
    noncharacter = 0xFDD0 <= code <= 0xFDEF or code & 0xFFFE == 0xFFFE
    return noncharacter or unicodedata.category(char) in _HIDDEN_CATEGORIES


def _is_visible(char: str) -> bool:
    return unicodedata.category(char)[0] in _VISIBLE_CATEGORIES and char not in _BLANK_CHARACTERS


def _reason_problem(reason: str) -> str | None:
    if not reason:
        return "required"
    if _LINE_BREAKS.intersection(reason):
        return "multiline"
    if _JOINER in reason:
        return "combined_emoji"
    if any(map(_is_hidden, reason)) or not any(map(_is_visible, reason)):
        return "hidden_character"
    if len(reason) < REASON_MIN:
        return "too_short"
    return "too_long" if len(reason) > REASON_MAX else None


def _date_problem(value: object, today: date, max_days: int) -> str | None:
    if problem := _text_problem(value):
        return problem
    if not f.is_date(value):
        return "not_a_date"
    days = (date.fromisoformat(str(value)) - today).days
    if days < 0:
        return "before_first_date"
    return "after_last_date" if days > max_days else None


def validate(
    body: Mapping[str, object], controls: Mapping[str, Mapping[str, Any]], today: date, max_days: int
) -> Registration:
    """Return the registration with its stored values, or raise with every problem.

    `controls` are the records of the catalog by ID. Only `reason` is trimmed.
    """
    problems: dict[str, str] = {}
    engine = body.get("engine", "")
    target_fields = _TARGET_FIELDS.get(engine) if isinstance(engine, str) else None
    allowed = _ALL_FIELDS if target_fields is None else {*_COMMON_FIELDS, *target_fields}
    if body.keys() - allowed:
        problems["body"] = "unknown_field"
    if target_fields is None:
        problems["engine"] = _text_problem(engine) or "format"
        raise InvalidRegistrationError(list(problems.items()))

    control_id = body.get("control_id", "")
    control: Mapping[str, Any] | None = None
    if problem := _text_problem(control_id) or (None if f.is_control_id(control_id) else "format"):
        problems["control_id"] = problem
    elif (control := controls.get(str(control_id))) is None:
        problems["control_id"] = "not_in_catalog"
    elif engine not in control["engines"] or (engine == "hook" and f.has_no_hooks(str(control_id))):
        problems["engine"] = "not_in_control"
        control = None

    reason = body.get("reason", "")
    if isinstance(reason, str):
        reason = _trimmed(reason)
    checked: dict[str, tuple[object, str | None]] = {
        "expires_on": (body.get("expires_on", ""), _date_problem(body.get("expires_on", ""), today, max_days)),
        "reason": (reason, _reason_problem(reason) if isinstance(reason, str) else "format"),
    }
    target = _check_hook(body, str(control_id), control) if engine == "hook" else _check_checkov(body)
    checked |= target
    problems |= {name: problem for name, (_, problem) in checked.items() if problem is not None}
    if problems:
        raise InvalidRegistrationError(list(problems.items()))
    return Registration(
        str(engine),
        str(control_id),
        str(body["expires_on"]),
        str(reason),
        {name: str(value) for name, (value, _) in target.items()},
    )


def _check_hook(
    body: Mapping[str, object], control_id: str, control: Mapping[str, Any] | None
) -> dict[str, tuple[object, str | None]]:
    """Value to store and problem of each field; without a control, nothing is compared with it."""
    account = body.get("account_id", "")
    region = body.get("region", "")
    region_problem = _scope_problem(region, f.is_region)
    if region_problem is None and control is not None and region not in control["regions"]:
        region_problem = "not_in_control"
    stack = body.get("stack_name", "")
    if isinstance(stack, str) and (instance := _STACK_SET_INSTANCE.fullmatch(stack)):
        stack = instance[1]
    checked = {
        "account_id": (account, _scope_problem(account, _is_account)),
        "region": (region, region_problem),
        "stack_name": (stack, _scope_problem(stack, _is_stack_name)),
    }
    if control_id in STACK_CONTROLS:
        if "logical_id" in body:
            checked["logical_id"] = (body["logical_id"], "not_allowed")
    elif control is not None or "logical_id" in body:
        logical_id = body.get("logical_id", "")
        checked["logical_id"] = (logical_id, _scope_problem(logical_id, _is_logical_id))
    return checked


def _check_checkov(body: Mapping[str, object]) -> dict[str, tuple[object, str | None]]:
    repo, branch = body.get("repo", ""), body.get("branch", "")
    checked = {
        "repo": (repo, _text_problem(repo) or (None if _is_repo(repo) else "format")),
        "branch": (branch, _text_problem(branch) or (None if _is_branch(branch) else "format")),
    }
    # Left out to cover every resource: when it is sent, an empty one is not accepted.
    if "resource" in body:
        resource = body["resource"]
        problem = "format" if resource == "" else _scope_problem(resource, _is_resource)
        checked["resource"] = (resource, problem)
    return checked
