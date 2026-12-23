"""The merged catalog of both engines."""

from collections.abc import Sequence
from dataclasses import dataclass, replace
from typing import Any

from controls_portal.application.ports.sources import SourceReader
from controls_portal.application.use_cases.load_source import LoadedSource, load_source
from controls_portal.domain.catalog import catalog_problem, merge

CONFLICT_REASON = "repeated id, or id of a different control"


@dataclass(frozen=True)
class Catalog:
    sources: list[LoadedSource]
    controls: list[dict[str, Any]]


class ReadCatalog:
    def __init__(self, readers: Sequence[SourceReader]) -> None:
        """The texts of the first reader win when both know a control."""
        self._readers = readers

    def __call__(self) -> Catalog:
        loaded = [load_source(reader, catalog_problem, dated=True) for reader in self._readers]
        controls, rejected = merge((item.state.source, item.records) for item in loaded)
        return Catalog([_with_rejected(item, rejected.get(item.state.source, 0)) for item in loaded], controls)


def _with_rejected(item: LoadedSource, count: int) -> LoadedSource:
    if not count:
        return item
    state = replace(item.state, records_left_out=item.state.records_left_out + count)
    return replace(item, state=state, left_out_reasons=item.left_out_reasons + (CONFLICT_REASON,) * count)
