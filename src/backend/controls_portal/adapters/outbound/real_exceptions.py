"""Real exceptions: the published copy of the Checkov file and the live table of the hooks."""

import time
from collections.abc import Callable
from typing import Any

import boto3
from boto3.dynamodb.types import TypeDeserializer
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

from controls_portal.adapters.outbound.published_documents import read_document, stored_envelope
from controls_portal.application.ports.publication import EXCEPTIONS_KEY, DocumentStore
from controls_portal.domain.errors import SourceUnavailableError
from controls_portal.domain.fields import SCHEMA_VERSION

CONNECT_TIMEOUT_SECONDS = 0.5
READ_TIMEOUT_SECONDS = 1.0
# For all the pages, so that a slow table does not take the whole answer with it.
SCAN_BUDGET_SECONDS = 2.5
MAX_PAGES = 100
# Attributes of the table that are not part of the contract.
INTERNAL_ATTRIBUTES = ("exception_key", "expires_ttl")


def create_table_client() -> Any:
    config = Config(
        connect_timeout=CONNECT_TIMEOUT_SECONDS,
        read_timeout=READ_TIMEOUT_SECONDS,
        retries={"total_max_attempts": 1, "mode": "standard"},
    )
    return boto3.client("dynamodb", config=config)


class PublishedExceptions:
    """The copy of the Checkov exceptions."""

    source = "checkov"

    def __init__(self, store: DocumentStore) -> None:
        self._store = store

    def read(self) -> object:
        return stored_envelope(read_document(self._store, EXCEPTIONS_KEY))


class ExceptionsTable:
    """The hook exceptions, read live on every load. Expired ones stay until the table drops them."""

    source = "hook"

    def __init__(self, client: Any, table: str, clock: Callable[[], float] = time.monotonic) -> None:
        self._client = client
        self._table = table
        self._clock = clock

    def read(self) -> object:
        """Return every record or none: a part of the table is never presented as all of it."""
        try:
            records = self._scan()
        except (BotoCoreError, ClientError) as error:
            code = error.response.get("Error", {}).get("Code") if isinstance(error, ClientError) else None
            raise SourceUnavailableError(str(code or type(error).__name__)) from error
        return {"schema_version": SCHEMA_VERSION, "source": self.source, "records": records}

    def _scan(self) -> list[dict[str, Any]]:
        deserialize = TypeDeserializer().deserialize
        deadline = self._clock() + SCAN_BUDGET_SECONDS
        records: list[dict[str, Any]] = []
        page: dict[str, Any] = {"TableName": self._table, "ConsistentRead": True}
        for _ in range(MAX_PAGES):
            if deadline - self._clock() < CONNECT_TIMEOUT_SECONDS + READ_TIMEOUT_SECONDS:
                raise SourceUnavailableError("ScanTooLong")
            answer = self._client.scan(**page)
            records += [
                {name: deserialize(value) for name, value in item.items() if name not in INTERNAL_ATTRIBUTES}
                for item in answer["Items"]
            ]
            if "LastEvaluatedKey" not in answer:
                return records
            page["ExclusiveStartKey"] = answer["LastEvaluatedKey"]
        raise SourceUnavailableError("TooManyPages")
