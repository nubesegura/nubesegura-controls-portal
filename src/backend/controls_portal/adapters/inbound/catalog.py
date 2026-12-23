"""`GET /api/catalog`."""

from collections.abc import Mapping
from typing import Any

from controls_portal.adapters.inbound.api import App, Response, serve, source_states
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.read_catalog import ReadCatalog
from controls_portal.domain.access import Access

ROUTE = "catalog"


def catalog_app(authorizer: Authorizer, read: ReadCatalog, data_mode: str) -> App:
    def produce(access: Access) -> Mapping[str, Any]:
        catalog = read()
        return {
            "data_mode": data_mode,
            "can_view_exceptions": access >= Access.ADMIN,
            "sources": source_states(catalog.sources),
            "controls": catalog.controls,
        }

    def app(event: Mapping[str, Any]) -> Response:
        return serve(event, route=ROUTE, authorizer=authorizer, required=Access.READER, produce=produce, compress=True)

    return app
