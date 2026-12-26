"""Where a registration is recorded and where it goes."""

from dataclasses import dataclass
from datetime import datetime
from typing import Protocol

from controls_portal.domain.registration import Registration


@dataclass(frozen=True)
class Actor:
    """Who registers and when: from the verified identity and the server, never from the request."""

    sub: str
    creator: str
    reference: str
    at: datetime


class AuditTrail(Protocol):
    """Every method raises AuditUnavailableError when the record cannot be written."""

    def intent(self, registration: Registration, actor: Actor) -> None:
        """Record what is about to be registered, without its reason."""

    def result(self, registration: Registration, actor: Actor, result: str) -> None:
        """Record how it ended."""


class Destination(Protocol):
    def register(self, registration: Registration, actor: Actor) -> str:
        """Take the exception of one engine and return the result of the answer."""
