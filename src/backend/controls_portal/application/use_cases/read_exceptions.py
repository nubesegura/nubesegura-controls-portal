"""The exceptions of both sources, expired ones included."""

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

from controls_portal.application.ports.sources import SourceReader
from controls_portal.application.use_cases.load_source import LoadedSource, load_source
from controls_portal.domain.security_exceptions import exception_problem


@dataclass(frozen=True)
class SecurityExceptions:
    sources: list[LoadedSource]
    exceptions: list[dict[str, Any]]


class ReadExceptions:
    def __init__(self, readers: Sequence[SourceReader]) -> None:
        self._readers = readers

    def __call__(self) -> SecurityExceptions:
        # Hook exceptions are read live: only the copy of the Checkov file has a publication date.
        loaded = [load_source(reader, exception_problem, dated=reader.source == "checkov") for reader in self._readers]
        return SecurityExceptions(loaded, [record for item in loaded for record in item.records])
