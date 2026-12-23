"""Failures of the portal. Their messages never carry data, and identifiers only where a class says so."""


class IdentityUnavailableError(Exception):
    """The groups of the user could not be read."""


class SourceUnavailableError(Exception):
    """A data source did not answer or its document cannot be used."""


class StoreUnavailableError(Exception):
    """The published documents could not be read or written."""


class WriteConflictError(Exception):
    """A stored document changed after it was read."""


class PublicationRejectedError(Exception):
    """A publication that stores nothing. Only the message of a catalog may name control IDs."""

    def __init__(self, message: str, reasons: tuple[str, ...] = ()) -> None:
        super().__init__(message)
        # One per record that does not meet the contract, for the logs.
        self.reasons = reasons
        # Known once the envelope is valid.
        self.kind: str | None = None
        self.source: str | None = None
