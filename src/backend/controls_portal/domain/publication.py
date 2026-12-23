"""Rules of a publication that need no store (design 4.2)."""

from collections.abc import Callable

from controls_portal.domain import fields as f
from controls_portal.domain.catalog import CATALOG_FIELDS, Record, catalog_problem, different_controls
from controls_portal.domain.security_exceptions import EXCEPTION_FIELDS, exception_problem

SOURCES = ("hook", "checkov")
REPEATED_REASON = "repeated id"
_TEXTS = ("title", "description", "prevents")

# Per kind: the check of its records, and the fields that only the other kind has.
_KINDS: dict[str, tuple[Callable[[object, str], str | None], frozenset[str]]] = {
    "catalog": (catalog_problem, EXCEPTION_FIELDS - CATALOG_FIELDS),
    "exceptions": (exception_problem, CATALOG_FIELDS - EXCEPTION_FIELDS - {"schema_version"}),
}
KINDS = tuple(_KINDS)

_ENVELOPE: dict[str, f.Check] = {
    "schema_version": f.one_of(f.SCHEMA_VERSION),
    "source": f.one_of(*SOURCES),
    "published_at": f.is_timestamp,
    "records": lambda value: isinstance(value, list),
}


def envelope_problem(document: object) -> str | None:
    return f.first_problem(document, _ENVELOPE, {})


def positions_of_other_kind(kind: str, records: list[object]) -> list[int]:
    """Positions, from 1, of the records that carry a field of the other kind."""
    foreign = _KINDS[kind][1]
    return [n for n, record in enumerate(records, 1) if isinstance(record, dict) and record.keys() & foreign]


def record_problems(kind: str, source: str, records: list[object]) -> dict[int, str]:
    """What is wrong with each invalid record, by position from 1."""
    check = _KINDS[kind][0]
    return {n: problem for n, record in enumerate(records, 1) if (problem := check(record, source)) is not None}


def unique_by_id(records: dict[int, Record]) -> tuple[list[Record], list[int], set[str]]:
    """Keep the first record of each ID; report the repeated positions and the IDs used for two controls."""
    kept: dict[str, Record] = {}
    repeated: list[int] = []
    conflicts: set[str] = set()
    for position, record in records.items():
        first = kept.get(record["id"])
        if first is None:
            kept[record["id"]] = record
        elif different_controls(first, record):
            conflicts.add(record["id"])
        else:
            repeated.append(position)
    return list(kept.values()), repeated, conflicts


def compare_sources(own: list[Record], other: list[Record]) -> tuple[list[str], list[str]]:
    """Return the IDs that are a different control in the other source, and those whose texts differ."""
    theirs = {record["id"]: record for record in other}
    conflicts, changed = set(), set()
    for record in own:
        found = theirs.get(record["id"])
        if found is None:
            continue
        if different_controls(found, record):
            conflicts.add(record["id"])
        elif any(found[name] != record[name] for name in _TEXTS):
            changed.add(record["id"])
    return sorted(conflicts), sorted(changed)
