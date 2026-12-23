"""Fake documents packaged for the sample mode."""

import json
from pathlib import Path

from controls_portal.domain.errors import SourceUnavailableError


class SampleDocument:
    def __init__(self, source: str, path: Path) -> None:
        self._source = source
        self._path = path

    @property
    def source(self) -> str:
        return self._source

    def read(self) -> object:
        """Return the sample without its mark, in the published format."""
        try:
            document = json.loads(self._path.read_bytes().decode("utf-8"))
        except (OSError, ValueError, RecursionError) as error:
            raise SourceUnavailableError(type(error).__name__) from error
        if isinstance(document, dict):
            document.pop("sample", None)
        return document
