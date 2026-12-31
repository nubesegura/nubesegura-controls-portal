"""Checks of the fields of the shared contract, without unknown fields.

A test keeps the result equal to the one of the JSON schemas in `schemas/`.
"""

import re
from collections.abc import Callable, Mapping
from datetime import date, datetime

SCHEMA_VERSION = "0.3"
# The longest an exception may last under this version of the contract.
MAX_DAYS_AHEAD = 180

Check = Callable[[object], bool]


def is_text(value: object) -> bool:
    return isinstance(value, str) and value != ""


def is_bool(value: object) -> bool:
    return isinstance(value, bool)


def matching(pattern: str) -> Check:
    compiled = re.compile(pattern, re.ASCII)
    return lambda value: isinstance(value, str) and compiled.fullmatch(value) is not None


def one_of(*allowed: str) -> Check:
    return lambda value: isinstance(value, str) and value in allowed


def list_of(item: Check, *, non_empty: bool = False, unique: bool = False) -> Check:
    def check(value: object) -> bool:
        if not isinstance(value, list) or (non_empty and not value) or not all(map(item, value)):
            return False
        return not unique or len(set(value)) == len(value)

    return check


def object_of(required: Mapping[str, Check], optional: Mapping[str, Check] | None = None) -> Check:
    return lambda value: first_problem(value, required, optional or {}) is None


def first_problem(value: object, required: Mapping[str, Check], optional: Mapping[str, Check]) -> str | None:
    """Name what is wrong with an object, without repeating any of its values."""
    if not isinstance(value, dict):
        return "not an object"
    if value.keys() - required.keys() - optional.keys():
        return "unknown field"
    if required.keys() - value.keys():
        return "missing field"
    checks = {**required, **optional}
    return next((f"invalid field: {name}" for name, item in value.items() if not checks[name](item)), None)


def is_date(value: object) -> bool:
    if not matching(r"\d{4}-\d{2}-\d{2}")(value):
        return False
    try:
        date.fromisoformat(str(value))
    except ValueError:
        return False
    return True


_timestamp_shape = matching(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z")


def is_timestamp(value: object) -> bool:
    """A moment in UTC that exists."""
    if not _timestamp_shape(value):
        return False
    try:
        datetime.fromisoformat(str(value))
    except ValueError:
        return False
    return True


is_control_id = matching(r"SC-(AWS|GCP)-[A-Z0-9]+-\d{3}")


def has_no_hooks(control_id: str) -> bool:
    """Hooks exist only in AWS."""
    return control_id.startswith("SC-GCP-")


is_region = matching(r"[a-z]{2}(-[a-z]+)+-\d")
