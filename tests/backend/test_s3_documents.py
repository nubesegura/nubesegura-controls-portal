"""The data bucket adapter against the stubbed service model."""

import io
from typing import Any

import boto3
import pytest
from botocore.response import StreamingBody
from botocore.stub import Stubber

from controls_portal.adapters.outbound.s3_documents import S3DocumentStore, create_client, create_reader_client
from controls_portal.application.ports.publication import StoredDocument
from controls_portal.application.use_cases.publish import LATEST_ATTEMPT_START_SECONDS
from controls_portal.domain.errors import StoreUnavailableError, WriteConflictError

PUT = {"Bucket": "b", "Key": "k", "Body": b"{}", "ContentType": "application/json"}


@pytest.fixture
def client() -> Any:
    return boto3.client("s3", region_name="us-east-2")


def test_read_returns_the_version_and_only_a_404_means_nothing_yet(client: Any) -> None:
    with Stubber(client) as stub:
        answer = {"Body": StreamingBody(io.BytesIO(b"{}"), 2), "ETag": '"e1"'}
        stub.add_response("get_object", answer, {"Bucket": "b", "Key": "k"})
        stub.add_client_error("get_object", "NoSuchKey", http_status_code=404)
        stub.add_client_error("get_object", "AccessDenied", http_status_code=403)
        store = S3DocumentStore(client, "b")

        assert store.read("k") == StoredDocument(b"{}", '"e1"')
        assert store.read("k") is None
        with pytest.raises(StoreUnavailableError, match="AccessDenied"):
            store.read("k")


def test_writes_carry_their_condition_and_a_refusal_is_a_conflict(client: Any) -> None:
    with Stubber(client) as stub:
        stub.add_response("put_object", {}, PUT | {"IfNoneMatch": "*"})
        stub.add_response("put_object", {}, PUT | {"IfMatch": '"e1"'})
        for code, status in (("PreconditionFailed", 412), ("ConditionalRequestConflict", 409), ("NoSuchKey", 404)):
            stub.add_client_error("put_object", code, http_status_code=status)
        stub.add_response("put_object", {}, PUT)
        stub.add_client_error("put_object", "AccessDenied", http_status_code=403)
        store = S3DocumentStore(client, "b")

        store.write_if_unchanged("k", b"{}", None)
        store.write_if_unchanged("k", b"{}", '"e1"')
        for _ in range(3):
            with pytest.raises(WriteConflictError):
                store.write_if_unchanged("k", b"{}", '"e1"')
        store.replace("k", b"{}")
        with pytest.raises(StoreUnavailableError):
            store.replace("k", b"{}")
        stub.assert_no_pending_responses()


def test_every_call_of_a_publication_fits_in_the_time_of_the_function(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-2")

    config = create_client().meta.config
    call = config.connect_timeout + config.read_timeout

    assert config.retries["total_max_attempts"] == 1
    # A first attempt reads and writes; a later one only starts if it can also end.
    assert LATEST_ATTEMPT_START_SECONDS + 2 * call < 10
    assert create_reader_client().meta.config.read_timeout == 1.0
