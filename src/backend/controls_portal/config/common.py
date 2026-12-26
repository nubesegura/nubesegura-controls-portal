"""Composition shared by the functions: settings, logs, authorization and the closed door."""

import logging
import time
from collections.abc import Callable, Mapping, Sequence
from typing import Any

from controls_portal.adapters.inbound.api import App, Response, refuse
from controls_portal.adapters.outbound.identity_store import (
    LOOKUP_BUDGET_SECONDS,
    IdentityStoreDirectory,
    create_client,
)
from controls_portal.application.ports.identity import IdentityDirectory
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.config.observability import configure_logging
from controls_portal.config.settings import ConfigurationError, Settings, load_settings, log_level


def build(
    environ: Mapping[str, str],
    route: str,
    wire: Callable[[Settings, Authorizer], App],
    directory: IdentityDirectory | None,
    real_variables: Sequence[str] = (),
    *,
    lookup_seconds: float = LOOKUP_BUDGET_SECONDS,
) -> App:
    """Wire a function; with a wrong configuration it answers 503 and nothing else."""
    configure_logging(log_level(environ))
    try:
        settings = load_settings(environ, real_variables)
    except ConfigurationError as error:
        logging.getLogger("controls_portal.config").error("configuration_error", extra={"reason": str(error)})

        def closed(event: Mapping[str, Any]) -> Response:
            return refuse(route, 503, event)

        return closed
    directory = directory or IdentityStoreDirectory(create_client(), settings.identity_store_id, budget=lookup_seconds)
    # Wall clock: a monotonic one may stand still while the execution environment is frozen.
    return wire(settings, Authorizer(directory, settings.group_ids, time.time))
