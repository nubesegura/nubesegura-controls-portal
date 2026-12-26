"""Composition of the exceptions function."""

from collections.abc import Mapping
from datetime import UTC, date, datetime
from typing import Any

from controls_portal.adapters.inbound.api import App
from controls_portal.adapters.inbound.security_exceptions import ROUTE, exceptions_app
from controls_portal.adapters.outbound.not_connected import NotConnected
from controls_portal.adapters.outbound.real_exceptions import (
    ExceptionsTable,
    PublishedExceptions,
    create_table_client,
)
from controls_portal.adapters.outbound.s3_documents import S3DocumentStore, create_reader_client
from controls_portal.adapters.outbound.sample_exceptions import SampleExceptions
from controls_portal.application.ports.identity import IdentityDirectory
from controls_portal.application.ports.publication import DocumentStore
from controls_portal.application.ports.sources import SourceReader
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.read_exceptions import ReadExceptions
from controls_portal.config.common import build
from controls_portal.config.settings import Settings


def _today() -> date:
    return datetime.now(UTC).date()


def build_exceptions(
    environ: Mapping[str, str],
    directory: IdentityDirectory | None = None,
    store: DocumentStore | None = None,
    table_client: Any = None,
) -> App:
    def wire(settings: Settings, authorizer: Authorizer) -> App:
        readers: list[SourceReader]
        if settings.data_mode == "real":
            # The table of the hooks is connected by having its name; the copy of the Checkov file, by the parameter.
            table: SourceReader = NotConnected("hook")
            if settings.exceptions_table:
                table = ExceptionsTable(table_client or create_table_client(), settings.exceptions_table)
            copy: SourceReader = NotConnected("checkov")
            if "checkov" in settings.connected_sources:
                copy = PublishedExceptions(store or S3DocumentStore(create_reader_client(), settings.data_bucket))
            readers = [table, copy]
        else:
            readers = [
                SampleExceptions(source, settings.samples_dir / f"exceptions-{source}.json", _today)
                for source in ("hook", "checkov")
            ]
        return exceptions_app(authorizer, ReadExceptions(readers), settings.data_mode, _today)

    return build(environ, ROUTE, wire, directory, ("DATA_BUCKET",))
