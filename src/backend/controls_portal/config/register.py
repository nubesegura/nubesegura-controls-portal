"""Composition of the registration function."""

from collections.abc import Callable, Mapping
from datetime import UTC, datetime

from controls_portal.adapters.inbound.api import App
from controls_portal.adapters.inbound.register import ROUTE, register_app
from controls_portal.adapters.outbound.sample_documents import SampleDocument
from controls_portal.adapters.outbound.simulated_registration import NoAudit, SimulatedDestination
from controls_portal.application.ports.identity import IdentityDirectory
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.read_catalog import ReadCatalog
from controls_portal.application.use_cases.register import RegisterException
from controls_portal.config.common import build
from controls_portal.config.settings import Settings
from controls_portal.domain.registration import ENGINES, accepting_engines

# Shorter than the one of the reads: the registration needs the rest of the time of the function.
LOOKUP_SECONDS = 4.0


def _now() -> datetime:
    return datetime.now(UTC)


def build_register(
    environ: Mapping[str, str], directory: IdentityDirectory | None = None, now: Callable[[], datetime] = _now
) -> App:
    def wire(settings: Settings, authorizer: Authorizer) -> App:
        # Read only when an engine accepts registrations, which today is in the sample mode.
        readers = [SampleDocument(source, settings.samples_dir / f"catalog-{source}.json") for source in ENGINES]
        destinations = {engine: SimulatedDestination() for engine in accepting_engines(settings.data_mode)}
        register = RegisterException(ReadCatalog(readers), destinations, NoAudit(), now, settings.connected_sources)
        return register_app(authorizer, register)

    return build(environ, ROUTE, wire, directory, lookup_seconds=LOOKUP_SECONDS)
