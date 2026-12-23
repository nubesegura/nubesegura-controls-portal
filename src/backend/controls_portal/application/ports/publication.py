"""Where the published documents are kept."""

from dataclasses import dataclass
from typing import Protocol

CATALOG_KEY = "catalog/catalog.json"
EXCEPTIONS_KEY = "exceptions/checkov.json"


@dataclass(frozen=True)
class StoredDocument:
    body: bytes
    version: str


class DocumentStore(Protocol):
    """Every method raises StoreUnavailableError when the store cannot answer."""

    def read(self, key: str) -> StoredDocument | None:
        """Return the document, or None only when there is none yet."""

    def write_if_unchanged(self, key: str, body: bytes, version: str | None) -> None:
        """Write only if the stored version is still this one, None meaning that there is no document.

        Raise WriteConflictError otherwise.
        """

    def replace(self, key: str, body: bytes) -> None:
        """Write whatever is stored."""
