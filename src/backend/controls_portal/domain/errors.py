"""Failures of the portal. Their messages never carry data, and identifiers only where a class says so."""


class IdentityUnavailableError(Exception):
    """The groups of the user could not be read."""


class SourceUnavailableError(Exception):
    """A data source did not answer or its document cannot be used."""


class SourceNotConnectedError(SourceUnavailableError):
    """A source that the deployment does not connect yet. It is expected, not a failure."""


class StoreUnavailableError(Exception):
    """The published documents could not be read or written."""


class WriteConflictError(Exception):
    """A stored document changed after it was read."""


class InvalidRegistrationError(Exception):
    """A request to register that does not meet the rules. It carries field and problem names, never values."""

    def __init__(self, problems: list[tuple[str, str]]) -> None:
        super().__init__("InvalidRegistration")
        self.problems = problems


class RegistrationUnavailableError(Exception):
    """Nothing can be registered now. The message is a code."""


class CatalogUnavailableError(RegistrationUnavailableError):
    """The catalog needed to validate cannot be read."""

    def __init__(self, source: str, reason: str) -> None:
        super().__init__(reason)
        self.source = source


class EngineNotConnectedError(RegistrationUnavailableError):
    """The source of the engine of the request is not connected. The message is the engine."""


class AuditUnavailableError(RegistrationUnavailableError):
    """The audit record could not be written."""


class PublicationRejectedError(Exception):
    """A publication that stores nothing. Only the message of a catalog may name control IDs."""

    def __init__(self, message: str, reasons: tuple[str, ...] = ()) -> None:
        super().__init__(message)
        # One per record that does not meet the contract, for the logs.
        self.reasons = reasons
        # Known once the envelope is valid.
        self.kind: str | None = None
        self.source: str | None = None
