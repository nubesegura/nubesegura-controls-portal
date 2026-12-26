"""The readers of the real sources (design 4.1 and 5): what is published is what the portal shows."""

from typing import Any

import boto3
import pytest
from botocore.stub import Stubber
from conftest import SAMPLES, Directory, body, event
from test_publish import Store, envelope, send

from controls_portal.adapters.outbound.real_exceptions import MAX_PAGES, ExceptionsTable, create_table_client
from controls_portal.application.ports.publication import CATALOG_KEY, EXCEPTIONS_KEY, StoredDocument
from controls_portal.config.catalog import build_catalog
from controls_portal.config.security_exceptions import build_exceptions
from controls_portal.domain.errors import SourceUnavailableError, StoreUnavailableError

TABLE = "example-table"
SCAN = {"TableName": TABLE, "ConsistentRead": True}
KEY = {"account_id": {"S": "000000000000"}, "exception_key": {"S": "k1"}}


@pytest.fixture
def client() -> Any:
    return boto3.client("dynamodb", region_name="us-east-2")


@pytest.fixture
def real(environ: dict[str, str]) -> dict[str, str]:
    # The samples stay reachable, to show that the real mode never reads them.
    names = {"DATA_MODE": "real", "DATA_BUCKET": "example-bucket", "EXCEPTIONS_TABLE": TABLE}
    return environ | names | {"CONNECTED_SOURCES": "both"}


def item(record: dict[str, Any]) -> dict[str, Any]:
    stored = record | {"exception_key": "k1"}
    return {name: {"S": value} for name, value in stored.items()} | {"expires_ttl": {"N": "1790000000"}}


def catalog(environ: dict[str, str], store: Store) -> dict[str, Any]:
    app = build_catalog(environ, Directory(ana=["Auditor"]), store)
    return body(app(event("ana")))


def exceptions(environ: dict[str, str], store: Store, client: Any) -> dict[str, Any]:
    app = build_exceptions(environ, Directory(ana=["SecOps"]), store, client)
    return body(app(event("ana")))


def states(answer: dict[str, Any]) -> dict[str, tuple[str, int]]:
    return {item["source"]: (item["status"], item["records_left_out"]) for item in answer["sources"]}


def test_the_published_catalog_is_read_back_merged_with_the_count_of_the_publication(real: dict[str, str]) -> None:
    store = Store()
    hook, checkov = envelope("catalog", "hook"), envelope("catalog", "checkov")
    send(store, "catalog", hook | {"records": [*hook["records"], {"id": "broken"}]})

    alone = catalog(real, store)
    send(store, "catalog", checkov)
    both = catalog(real, store)

    assert states(alone) == {"hook": ("available", 1), "checkov": ("unavailable", 0)}
    assert states(both) == {"hook": ("available", 1), "checkov": ("available", 0)}
    assert both["data_mode"] == "real" and both["sources"][0]["published_at"] == hook["published_at"]
    ids = [record["id"] for record in hook["records"] + checkov["records"]]
    assert sorted(card["id"] for card in both["controls"]) == sorted(set(ids)) and len(set(ids)) < len(ids)
    assert any(card["engines"] == ["hook", "checkov"] for card in both["controls"])


class Down(Store):
    def read(self, key: str) -> StoredDocument | None:
        raise StoreUnavailableError("AccessDenied")


@pytest.mark.parametrize(
    "stored",
    [
        None,
        b"not json",
        b"[]",
        b'{"sources": []}',
        b'{"sources": {"hook": {"records": []}}}',
        b'{"sources": {"hook": {"records_left_out": -1}}}',
    ],
)
def test_a_missing_or_broken_catalog_is_unavailable_and_never_replaced_by_samples(
    real: dict[str, str], stored: bytes | None
) -> None:
    store = Store() if stored is not None else Down()
    if stored is not None:
        store.replace(CATALOG_KEY, stored)

    answer = catalog(real, store)

    assert answer["controls"] == [] and states(answer)["hook"] == ("unavailable", 0)


def test_both_exception_sources_are_read_over_every_page(real: dict[str, str], client: Any) -> None:
    store = Store()
    copy_of_file = envelope("exceptions", "checkov")
    send(store, "exceptions", copy_of_file | {"records": [*copy_of_file["records"], {"source": "checkov"}]})
    first, second = envelope("exceptions", "hook")["records"][:2]
    expired = second | {"expires_on": "2020-01-01"}
    with Stubber(client) as stub:
        stub.add_response("scan", {"Items": [item(first)], "LastEvaluatedKey": KEY}, SCAN)
        rest = {"Items": [item(expired), item(first | {"expires_on": "soon"})]}
        stub.add_response("scan", rest, SCAN | {"ExclusiveStartKey": KEY})

        answer = exceptions(real, store, client)

        stub.assert_no_pending_responses()
    assert states(answer) == {"hook": ("available", 1), "checkov": ("available", 1)}
    # Expired records are returned, without the internal attributes of the table.
    assert answer["exceptions"] == [first, expired, *copy_of_file["records"]]
    # With real data no engine accepts registrations yet.
    assert answer["registration"]["engines"] == {"hook": "unavailable", "checkov": "unavailable"}
    assert answer["sources"][1]["published_at"] == copy_of_file["published_at"]


def test_each_exception_source_fails_on_its_own(real: dict[str, str], client: Any) -> None:
    with Stubber(client) as stub:
        stub.add_response("scan", {"Items": []}, SCAN)
        no_copy = exceptions(real, Store(), client)
        stub.add_client_error("scan", "AccessDeniedException")
        store = Store()
        store.replace(EXCEPTIONS_KEY, b'{"records_left_out": 0}')
        neither = exceptions(real, store, client)

    assert states(no_copy) == {"hook": ("available", 0), "checkov": ("unavailable", 0)}
    assert states(neither) == {"hook": ("unavailable", 0), "checkov": ("unavailable", 0)}
    assert no_copy["exceptions"] == neither["exceptions"] == []


def test_a_slow_or_endless_table_is_unavailable_and_never_partial(client: Any) -> None:
    page: dict[str, Any] = {"Items": [], "LastEvaluatedKey": KEY}
    seconds = iter(range(100))
    with Stubber(client) as stub:
        for _ in range(MAX_PAGES + 2):
            stub.add_response("scan", page)
        with pytest.raises(SourceUnavailableError, match="ScanTooLong"):
            ExceptionsTable(client, TABLE, lambda: next(seconds)).read()
        with pytest.raises(SourceUnavailableError, match="TooManyPages"):
            ExceptionsTable(client, TABLE, lambda: 0.0).read()


def test_the_table_client_has_one_short_attempt(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-2")

    config = create_table_client().meta.config

    assert (config.connect_timeout, config.read_timeout, config.retries["total_max_attempts"]) == (0.5, 1.0, 1)


@pytest.mark.parametrize(("build", "missing"), [("catalog", "DATA_BUCKET"), ("exceptions", "DATA_BUCKET")])
def test_the_real_mode_without_its_variables_answers_503(real: dict[str, str], build: str, missing: str) -> None:
    app = {"catalog": build_catalog, "exceptions": build_exceptions}[build]
    del real[missing]

    assert (
        app(real | {"SAMPLES_DIR": str(SAMPLES / build)}, Directory(ana=["SecOps"]))(event("ana"))["statusCode"] == 503
    )
