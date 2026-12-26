"""Register one exception: validate, audit, send it to its engine and audit the result."""

from collections.abc import Callable, Collection, Mapping
from dataclasses import dataclass
from datetime import datetime

from controls_portal.application.ports.registration import Actor, AuditTrail, Destination
from controls_portal.application.use_cases.read_catalog import Catalog
from controls_portal.domain.errors import (
    AuditUnavailableError,
    CatalogUnavailableError,
    EngineNotConnectedError,
    RegistrationUnavailableError,
)
from controls_portal.domain.fields import MAX_DAYS_AHEAD
from controls_portal.domain.registration import ENGINES, Registration, creator_of, validate

RESULT_ATTEMPTS = 2


@dataclass(frozen=True)
class Registered:
    result: str
    registration: Registration
    # False when the result could not be added to the audit.
    audit_complete: bool


class RegisterException:
    def __init__(
        self,
        read_catalog: Callable[[], Catalog],
        destinations: Mapping[str, Destination],
        audit: AuditTrail,
        now: Callable[[], datetime],
        connected: Collection[str],
    ) -> None:
        """`destinations` has only the engines that accept registrations now; `connected`, those with their source."""
        self._connected = connected
        self._read_catalog = read_catalog
        self._destinations = destinations
        self._audit = audit
        self._now = now

    def __call__(self, body: Mapping[str, object], sub: str, user_name: str, reference: str) -> Registered:
        engine = body.get("engine")
        if isinstance(engine, str) and engine in ENGINES and engine not in self._connected:
            raise EngineNotConnectedError(engine)
        if not self._destinations:
            raise RegistrationUnavailableError("NotAccepted")
        catalog = self._read_catalog()
        for source in catalog.sources:
            if source.state.source == body.get("engine") and not source.state.available:
                raise CatalogUnavailableError(source.state.source, source.unavailable_reason or "Unavailable")
        at = self._now()
        controls = {control["id"]: control for control in catalog.controls}
        registration = validate(body, controls, at.date(), MAX_DAYS_AHEAD)
        destination = self._destinations.get(registration.engine)
        if destination is None:
            raise RegistrationUnavailableError("NotAccepted")
        actor = Actor(sub, creator_of(user_name), reference, at)
        self._audit.intent(registration, actor)
        result = destination.register(registration, actor)
        return Registered(result, registration, self._record_result(registration, actor, result))

    def _record_result(self, registration: Registration, actor: Actor, result: str) -> bool:
        for _ in range(RESULT_ATTEMPTS):
            try:
                self._audit.result(registration, actor, result)
            except AuditUnavailableError:
                continue
            return True
        return False
