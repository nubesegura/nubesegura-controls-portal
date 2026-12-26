"""Composition of the catalog function. It must not import anything that reads exceptions."""

from collections.abc import Mapping

from controls_portal.adapters.inbound.api import App
from controls_portal.adapters.inbound.catalog import ROUTE, catalog_app
from controls_portal.adapters.outbound.not_connected import NotConnected
from controls_portal.adapters.outbound.published_documents import PublishedCatalog
from controls_portal.adapters.outbound.s3_documents import S3DocumentStore, create_reader_client
from controls_portal.adapters.outbound.sample_documents import SampleDocument
from controls_portal.application.ports.identity import IdentityDirectory
from controls_portal.application.ports.publication import DocumentStore
from controls_portal.application.ports.sources import SourceReader
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.read_catalog import ReadCatalog
from controls_portal.config.common import build
from controls_portal.config.settings import Settings

# The texts of the first one win.
_SOURCES = ("hook", "checkov")


def build_catalog(
    environ: Mapping[str, str], directory: IdentityDirectory | None = None, store: DocumentStore | None = None
) -> App:
    def wire(settings: Settings, authorizer: Authorizer) -> App:
        readers: list[SourceReader]
        if settings.data_mode == "real":
            bucket = store or S3DocumentStore(create_reader_client(), settings.data_bucket)
            readers = [
                PublishedCatalog(source, bucket) if source in settings.connected_sources else NotConnected(source)
                for source in _SOURCES
            ]
        else:
            readers = [SampleDocument(source, settings.samples_dir / f"catalog-{source}.json") for source in _SOURCES]
        return catalog_app(authorizer, ReadCatalog(readers), settings.data_mode)

    return build(environ, ROUTE, wire, directory, ("DATA_BUCKET",))
