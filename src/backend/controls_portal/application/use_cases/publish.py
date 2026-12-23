"""Validate the document of a publisher and store it (design 4.2)."""

import json
import time
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from typing import Any

from controls_portal.application.ports.publication import (
    CATALOG_KEY,
    EXCEPTIONS_KEY,
    DocumentStore,
    StoredDocument,
)
from controls_portal.domain.catalog import Record, catalog_problem
from controls_portal.domain.errors import PublicationRejectedError, StoreUnavailableError, WriteConflictError
from controls_portal.domain.publication import (
    KINDS,
    REPEATED_REASON,
    SOURCES,
    compare_sources,
    envelope_problem,
    positions_of_other_kind,
    record_problems,
    unique_by_id,
)

EXCEPTIONS_SOURCE = "checkov"
MAX_WRITE_ATTEMPTS = 5
# A later attempt than this could not end within the 10 seconds of the function.
LATEST_ATTEMPT_START_SECONDS = 2.0


@dataclass(frozen=True)
class Publication:
    kind: str
    source: str
    records: int
    # By position in the document, from 1.
    left_out: Mapping[int, str]
    # IDs of the catalog whose texts differ from the ones of the other source.
    changed_texts: tuple[str, ...] = ()


def _listed(values: list[int] | list[str]) -> str:
    return ", ".join(map(str, values))


def _body(document: Mapping[str, Any]) -> bytes:
    return json.dumps(document, separators=(",", ":")).encode("ascii")


def _reject_conflicts(ids: list[str]) -> None:
    if ids:
        raise PublicationRejectedError(f"different control under the same id: {_listed(ids)}")


def _stored_parts(stored: StoredDocument | None) -> dict[str, Any]:
    """The part of each source in the stored catalog. An unreadable catalog is never overwritten."""
    if stored is None:
        return {}
    try:
        parts = json.loads(stored.body)["sources"]
        readable = parts.keys() <= set(SOURCES) and all(isinstance(part["records"], list) for part in parts.values())
    except (ValueError, RecursionError, KeyError, TypeError, AttributeError) as error:
        raise StoreUnavailableError("StoredCatalogUnreadable") from error
    if not readable:
        raise StoreUnavailableError("StoredCatalogUnreadable")
    return dict(parts)


class Publish:
    def __init__(self, store: DocumentStore, clock: Callable[[], float] = time.monotonic) -> None:
        self._store = store
        self._clock = clock

    def __call__(self, kind: object, document: object) -> Publication:
        """Store the valid records, or raise and store nothing."""
        if not isinstance(kind, str) or kind not in KINDS:
            raise PublicationRejectedError("kind must be catalog or exceptions")
        problem = envelope_problem(document)
        if problem is not None or not isinstance(document, dict):
            raise PublicationRejectedError(f"invalid envelope: {problem}")
        source, records = document["source"], document["records"]
        if kind == "exceptions" and source != EXCEPTIONS_SOURCE:
            raise PublicationRejectedError(f"exceptions are only published by the source {EXCEPTIONS_SOURCE}")
        try:
            return self._publish(kind, source, document, records)
        except PublicationRejectedError as error:
            error.kind, error.source = kind, source
            raise

    def _publish(self, kind: str, source: str, document: dict[str, Any], records: list[Any]) -> Publication:
        foreign = positions_of_other_kind(kind, records)
        if foreign:
            raise PublicationRejectedError(f"fields of the other kind in the records at: {_listed(foreign)}")
        problems = record_problems(kind, source, records)
        valid = {n: record for n, record in enumerate(records, 1) if n not in problems}
        # An empty list means that there are no exceptions; a catalog is never empty.
        if not valid and (records or kind == "catalog"):
            reasons = tuple(f"record {n}: {problem}" for n, problem in problems.items())
            raise PublicationRejectedError(f"no valid record among {len(records)}", reasons)
        if kind == "exceptions":
            part = document | {"records": list(valid.values()), "records_left_out": len(problems)}
            self._store.replace(EXCEPTIONS_KEY, _body(part))
            return Publication(kind, source, len(valid), problems)
        own, repeated, conflicts = unique_by_id(valid)
        _reject_conflicts(sorted(conflicts))
        problems = dict(sorted((problems | dict.fromkeys(repeated, REPEATED_REASON)).items()))
        part = document | {"records": own, "records_left_out": len(problems)}
        changed = self._store_part(source, part, own)
        return Publication(kind, source, len(own), problems, changed)

    def _store_part(self, source: str, part: Mapping[str, Any], own: list[Record]) -> tuple[str, ...]:
        """Replace the part of one source; start again when another publication was faster."""
        started = self._clock()
        for attempt in range(MAX_WRITE_ATTEMPTS):
            if attempt and self._clock() - started > LATEST_ATTEMPT_START_SECONDS:
                raise PublicationRejectedError("the store is too slow; publish again")
            stored = self._store.read(CATALOG_KEY)
            parts = _stored_parts(stored)
            other = [
                record
                for name, item in parts.items()
                if name != source
                for record in item["records"]
                if catalog_problem(record, name) is None
            ]
            conflicts, changed = compare_sources(own, other)
            _reject_conflicts(conflicts)
            body = _body({"sources": parts | {source: part}})
            try:
                self._store.write_if_unchanged(CATALOG_KEY, body, stored.version if stored else None)
            except WriteConflictError:
                continue
            return tuple(changed)
        raise PublicationRejectedError("too many publications at the same time; publish again")
