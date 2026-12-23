"""Composition of the publication function."""

from collections.abc import Mapping
from typing import Any

from controls_portal.adapters.inbound.publish import App, publish_app, reject
from controls_portal.adapters.outbound.s3_documents import S3DocumentStore, create_client
from controls_portal.application.ports.publication import DocumentStore
from controls_portal.application.use_cases.publish import Publish
from controls_portal.config.observability import configure_logging
from controls_portal.config.settings import log_level


def build_publish(environ: Mapping[str, str], store: DocumentStore | None = None) -> App:
    """Wire the function; without its bucket it rejects every publication."""
    configure_logging(log_level(environ))
    bucket = environ.get("DATA_BUCKET", "")
    if not bucket:

        def closed(event: object) -> dict[str, Any]:
            raise reject("configuration error: DATA_BUCKET is missing")

        return closed
    return publish_app(Publish(store or S3DocumentStore(create_client(), bucket)))
