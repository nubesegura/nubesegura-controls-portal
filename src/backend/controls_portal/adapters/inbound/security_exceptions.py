"""`GET /api/exceptions`."""

from collections.abc import Callable, Mapping
from datetime import date
from typing import Any

from controls_portal.adapters.inbound.api import App, Response, serve, source_states
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.read_exceptions import ReadExceptions
from controls_portal.domain.access import Access
from controls_portal.domain.registration import registration_rules

ROUTE = "exceptions"


def exceptions_app(authorizer: Authorizer, read: ReadExceptions, data_mode: str, today: Callable[[], date]) -> App:
    def produce(_: Access) -> Mapping[str, Any]:
        found = read()
        return {
            "data_mode": data_mode,
            "sources": source_states(found.sources),
            "exceptions": found.exceptions,
            "registration": registration_rules(today(), data_mode),
        }

    def app(event: Mapping[str, Any]) -> Response:
        return serve(event, route=ROUTE, authorizer=authorizer, required=Access.ADMIN, produce=produce, compress=False)

    return app
