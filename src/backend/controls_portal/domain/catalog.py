"""Catalog records: validation and the merge of the two engines."""

from collections.abc import Iterable
from typing import Any

from controls_portal.domain import fields as f

Record = dict[str, Any]

_TOOLS = ("cloudformation", "terraform")
_RESOURCE = f.object_of({"type": f.is_text, "logical_id": f.is_text, "required_properties": f.list_of(f.is_text)})
_EXAMPLE = f.object_of({"compliant": f.is_text, "non_compliant": f.is_text})
_SEVERITY = f.one_of("INFORMATIONAL", "LOW", "MEDIUM", "HIGH", "CRITICAL")
_SECURITY_HUB = f.object_of({"control": f.is_text, "severity": _SEVERITY})
_MODE = f.one_of("WARN", "FAIL")

_REQUIRED: dict[str, f.Check] = {
    "schema_version": f.one_of(f.SCHEMA_VERSION),
    "id": f.is_control_id,
    "title": f.is_text,
    "description": f.is_text,
    "prevents": f.is_text,
    "engines": f.list_of(f.one_of("hook", "checkov"), non_empty=True, unique=True),
    "environments": f.list_of(f.one_of("dev", "prod"), non_empty=True, unique=True),
    "regions": f.list_of(f.is_region, unique=True),
    "security_hub": lambda value: value is None or _SECURITY_HUB(value),
    "coverage": f.object_of(dict.fromkeys(_TOOLS, f.is_bool)),
    "resources": f.object_of({}, dict.fromkeys(_TOOLS, _RESOURCE)),
    "examples": f.object_of({}, dict.fromkeys(_TOOLS, _EXAMPLE)),
}
# `severity` is the own one of a control without a Security Hub equivalent.
_OPTIONAL: dict[str, f.Check] = {"mode": f.object_of({}, {"dev": _MODE, "prod": _MODE}), "severity": _SEVERITY}


CATALOG_FIELDS = frozenset(_REQUIRED) | frozenset(_OPTIONAL)


def catalog_problem(record: object, source: str) -> str | None:
    problem = f.first_problem(record, _REQUIRED, _OPTIONAL)
    if problem is None and isinstance(record, dict):
        engines = record["engines"]
        if source not in engines or ("hook" in engines and f.has_no_hooks(record["id"])):
            return "invalid field: engines"
    return problem


def different_controls(first: Record, second: Record) -> bool:
    types = [record["resources"].get("cloudformation", {}).get("type") for record in (first, second)]
    if all(types) and types[0] != types[1]:
        return True
    hubs = [record["security_hub"] for record in (first, second)]
    return all(hubs) and hubs[0]["control"] != hubs[1]["control"]


def _union(first: list[str], second: list[str]) -> list[str]:
    return list(dict.fromkeys([*first, *second]))


def _merged(first: Record, second: Record) -> Record:
    """Join two records of one control; the texts of the first one win."""
    return {
        **second,
        **first,
        "engines": _union(first["engines"], second["engines"]),
        "environments": _union(first["environments"], second["environments"]),
        "regions": _union(first["regions"], second["regions"]),
        "security_hub": first["security_hub"] or second["security_hub"],
        "coverage": {tool: first["coverage"][tool] or second["coverage"][tool] for tool in _TOOLS},
        "resources": second["resources"] | first["resources"],
        "examples": second["examples"] | first["examples"],
    }


def merge(per_source: Iterable[tuple[str, list[Record]]]) -> tuple[list[Record], dict[str, int]]:
    """Merge by ID. A repeated ID, or one used for a different control, leaves the later record out."""
    cards: dict[str, Record] = {}
    rejected: dict[str, int] = {}
    for source, records in per_source:
        seen: set[str] = set()
        for record in records:
            control_id = record["id"]
            card = cards.get(control_id)
            if control_id in seen or (card is not None and different_controls(card, record)):
                rejected[source] = rejected.get(source, 0) + 1
                continue
            seen.add(control_id)
            cards[control_id] = record if card is None else _merged(card, record)
    return [cards[control_id] for control_id in sorted(cards)], rejected
