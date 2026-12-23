"""Real sources kept in the data bucket, in the form the publication stores them (design 4.2).

The catalog is one object, `{"sources": {"<source>": <envelope and records_left_out>}}`. This module reads no
exceptions: the reader of their copy is apart, so that the catalog function cannot load it.
"""

import json

from controls_portal.application.ports.publication import CATALOG_KEY, DocumentStore
from controls_portal.application.ports.sources import StoredEnvelope
from controls_portal.domain.errors import SourceUnavailableError, StoreUnavailableError


def read_document(store: DocumentStore, key: str) -> object:
    """Parse a published object, or raise SourceUnavailableError."""
    try:
        stored = store.read(key)
    except StoreUnavailableError as error:
        raise SourceUnavailableError(str(error)) from error
    if stored is None:
        raise SourceUnavailableError("NotPublished")
    try:
        return json.loads(stored.body)
    except (ValueError, RecursionError) as error:
        raise SourceUnavailableError(type(error).__name__) from error


def stored_envelope(part: object) -> StoredEnvelope:
    """Separate the count of the publication from the four fields of the contract."""
    if not isinstance(part, dict):
        raise SourceUnavailableError("InvalidStoredDocument")
    envelope = dict(part)
    count = envelope.pop("records_left_out", None)
    if type(count) is not int or count < 0:
        raise SourceUnavailableError("InvalidStoredDocument")
    return StoredEnvelope(envelope, count)


class PublishedCatalog:
    def __init__(self, source: str, store: DocumentStore) -> None:
        self._source = source
        self._store = store

    @property
    def source(self) -> str:
        return self._source

    def read(self) -> object:
        document = read_document(self._store, CATALOG_KEY)
        parts = document.get("sources") if isinstance(document, dict) else None
        if not isinstance(parts, dict):
            raise SourceUnavailableError("InvalidStoredDocument")
        if self._source not in parts:
            raise SourceUnavailableError("NotPublished")
        return stored_envelope(parts[self._source])
