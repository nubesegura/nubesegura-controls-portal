"""Read one source and keep only the records that meet the contract."""

from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

from controls_portal.application.ports.sources import SourceReader, StoredEnvelope
from controls_portal.domain.errors import SourceNotConnectedError, SourceUnavailableError
from controls_portal.domain.fields import SCHEMA_VERSION, is_timestamp

RecordCheck = Callable[[object, str], str | None]

_ENVELOPE = {"schema_version", "source", "published_at", "records"}


@dataclass(frozen=True)
class SourceState:
    source: str
    available: bool
    published_at: str | None = None
    records_left_out: int = 0
    # False for a source that the deployment does not connect yet.
    connected: bool = True


@dataclass(frozen=True)
class LoadedSource:
    state: SourceState
    records: list[dict[str, Any]] = field(default_factory=list)
    left_out_reasons: tuple[str, ...] = ()
    unavailable_reason: str | None = None


def load_source(reader: SourceReader, check: RecordCheck, *, dated: bool) -> LoadedSource:
    """Load a source; `dated` says that its envelope must carry a publication date."""

    def unavailable(reason: str) -> LoadedSource:
        return LoadedSource(SourceState(reader.source, available=False), unavailable_reason=reason)

    try:
        document = reader.read()
    except SourceNotConnectedError:
        return LoadedSource(SourceState(reader.source, available=False, connected=False))
    except SourceUnavailableError as error:
        return unavailable(str(error))
    left_out_before = 0
    if isinstance(document, StoredEnvelope):
        left_out_before = document.records_left_out
        document = document.envelope
    if not isinstance(document, dict) or document.keys() - _ENVELOPE or document.get("source") != reader.source:
        return unavailable("invalid envelope")
    records = document.get("records")
    published_at = document.get("published_at") if dated else None
    if not isinstance(records, list) or (dated and not is_timestamp(published_at)):
        return unavailable("invalid envelope")
    if document.get("schema_version") == SCHEMA_VERSION:
        problems = [check(record, reader.source) for record in records]
    elif records:
        problems = ["unknown schema_version"] * len(records)
    else:
        # With nothing to count, "available and empty" would read as "there is nothing".
        return unavailable("unknown schema_version")
    reasons = tuple(problem for problem in problems if problem is not None)
    state = SourceState(reader.source, True, published_at, left_out_before + len(reasons))
    valid = [record for record, problem in zip(records, problems, strict=True) if problem is None]
    return LoadedSource(state, valid, reasons)
