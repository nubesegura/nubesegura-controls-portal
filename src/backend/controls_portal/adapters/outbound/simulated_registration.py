"""The sample mode: the request is checked like a real one, and nothing is written or prepared."""

from controls_portal.application.ports.registration import Actor
from controls_portal.domain.registration import Registration


class SimulatedDestination:
    def register(self, registration: Registration, actor: Actor) -> str:
        return "simulated"


class NoAudit:
    """A simulation leaves only the access record of the logs."""

    def intent(self, registration: Registration, actor: Actor) -> None:
        return None

    def result(self, registration: Registration, actor: Actor, result: str) -> None:
        return None
