"""The published documents in the data bucket, written with the conditions of S3."""

from typing import Any

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

from controls_portal.application.ports.publication import StoredDocument
from controls_portal.domain.errors import StoreUnavailableError, WriteConflictError

CONNECT_TIMEOUT_SECONDS = 1
READ_TIMEOUT_SECONDS = 2
# A function that serves users looks up their groups first and has to answer when a source does not.
READER_CONNECT_TIMEOUT_SECONDS = 0.5
READER_READ_TIMEOUT_SECONDS = 1.0
# Another writer changed, created or removed the object after it was read.
_CONFLICT_CODES = ("PreconditionFailed", "ConditionalRequestConflict", "NoSuchKey")


def _client(connect_timeout: float, read_timeout: float) -> Any:
    # No retries of the SDK: their backoff has no deadline within the time of the function.
    config = Config(
        connect_timeout=connect_timeout,
        read_timeout=read_timeout,
        retries={"total_max_attempts": 1, "mode": "standard"},
    )
    return boto3.client("s3", config=config)


def create_client() -> Any:
    return _client(CONNECT_TIMEOUT_SECONDS, READ_TIMEOUT_SECONDS)


def create_reader_client() -> Any:
    return _client(READER_CONNECT_TIMEOUT_SECONDS, READER_READ_TIMEOUT_SECONDS)


def _code(error: BotoCoreError | ClientError) -> str:
    if isinstance(error, ClientError):
        return str(error.response.get("Error", {}).get("Code", "ClientError"))
    return type(error).__name__


class S3DocumentStore:
    def __init__(self, client: Any, bucket: str) -> None:
        self._client = client
        self._bucket = bucket

    def read(self, key: str) -> StoredDocument | None:
        try:
            found = self._client.get_object(Bucket=self._bucket, Key=key)
            return StoredDocument(found["Body"].read(), found["ETag"])
        except (BotoCoreError, ClientError) as error:
            # With s3:ListBucket only a missing object answers 404; a denied one answers 403.
            if _code(error) == "NoSuchKey":
                return None
            raise StoreUnavailableError(_code(error)) from error

    def write_if_unchanged(self, key: str, body: bytes, version: str | None) -> None:
        condition = {"IfNoneMatch": "*"} if version is None else {"IfMatch": version}
        try:
            self._put(key, body, **condition)
        except (BotoCoreError, ClientError) as error:
            if _code(error) in _CONFLICT_CODES:
                raise WriteConflictError from error
            raise StoreUnavailableError(_code(error)) from error

    def replace(self, key: str, body: bytes) -> None:
        try:
            self._put(key, body)
        except (BotoCoreError, ClientError) as error:
            raise StoreUnavailableError(_code(error)) from error

    def _put(self, key: str, body: bytes, **condition: str) -> None:
        self._client.put_object(Bucket=self._bucket, Key=key, Body=body, ContentType="application/json", **condition)
