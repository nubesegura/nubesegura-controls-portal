"""Publication (design 4.2, acceptance checks 14 and 15) against an in-memory store with conditional writes."""

import copy
import importlib
import json
import threading
from typing import Any

import pytest
from conftest import SAMPLES

from controls_portal.adapters.inbound.publish import MAX_EVENT_BYTES, publish_app
from controls_portal.application.ports.publication import CATALOG_KEY, EXCEPTIONS_KEY, StoredDocument
from controls_portal.application.use_cases.publish import MAX_WRITE_ATTEMPTS, Publish
from controls_portal.config.publish import build_publish
from controls_portal.domain.errors import PublicationRejectedError, StoreUnavailableError, WriteConflictError


class Store:
    """Objects with a version each, written under the same conditions as the bucket."""

    def __init__(self) -> None:
        self.objects: dict[str, StoredDocument] = {}
        self.writes = 0
        self.conflicts = 0
        self.meet: threading.Barrier | None = None
        self._lock = threading.Lock()
        self._met: set[int] = set()

    def read(self, key: str) -> StoredDocument | None:
        found = self.objects.get(key)
        # Each thread waits once, after its first read: all of them hold the same version.
        if self.meet is not None and threading.get_ident() not in self._met:
            self._met.add(threading.get_ident())
            self.meet.wait(timeout=5)
        return found

    def write_if_unchanged(self, key: str, body: bytes, version: str | None) -> None:
        with self._lock:
            current = self.objects.get(key)
            if (current.version if current else None) != version:
                self.conflicts += 1
                raise WriteConflictError
            self.replace(key, body)

    def replace(self, key: str, body: bytes) -> None:
        self.writes += 1
        self.objects[key] = StoredDocument(body, f"v{self.writes}")

    def document(self, key: str) -> Any:
        return json.loads(self.objects[key].body)


def envelope(kind: str, source: str) -> dict[str, Any]:
    """A sample turned into the published format."""
    document: dict[str, Any] = json.loads((SAMPLES / kind / f"{kind}-{source}.json").read_text(encoding="utf-8"))
    del document["sample"]
    for record in document["records"]:
        if record.pop("expires_in_days", None) is not None:
            record["expires_on"] = "2026-06-30"
    return document


def send(store: Store, kind: str, document: object) -> dict[str, Any]:
    return publish_app(Publish(store))({"kind": kind, "document": document})


def rejection(store: Store, event: object) -> str:
    before = dict(store.objects)
    with pytest.raises(PublicationRejectedError) as raised:
        publish_app(Publish(store))(event)
    assert store.objects == before, "nothing is written"
    assert raised.value.__suppress_context__
    return str(raised.value)


def one_record(source: str, **changes: Any) -> dict[str, Any]:
    document = envelope("catalog", source)
    shared = next(item for item in envelope("catalog", "hook")["records"] if len(item["engines"]) == 1)
    document["records"] = [shared | {"engines": [source]} | changes]
    return document


def test_both_sources_and_the_exceptions_are_stored_and_replaced_by_their_own_publisher() -> None:
    store = Store()
    hook, checkov = envelope("catalog", "hook"), envelope("catalog", "checkov")
    send(store, "catalog", hook)
    answer = send(store, "catalog", checkov)
    send(store, "exceptions", envelope("exceptions", "checkov"))

    assert answer["status"] == "published" and answer["records"] == len(checkov["records"])
    stored = store.document(CATALOG_KEY)["sources"]
    assert stored == {"hook": hook | {"records_left_out": 0}, "checkov": checkov | {"records_left_out": 0}}
    assert store.document(EXCEPTIONS_KEY) == envelope("exceptions", "checkov") | {"records_left_out": 0}

    send(store, "catalog", checkov | {"records": checkov["records"][:1]})
    assert len(store.document(CATALOG_KEY)["sources"]["checkov"]["records"]) == 1
    assert store.document(CATALOG_KEY)["sources"]["hook"]["records"] == hook["records"]


def rejected_events() -> list[tuple[str, object]]:
    catalog, exceptions = envelope("catalog", "checkov"), envelope("exceptions", "checkov")
    marked = json.loads((SAMPLES / "catalog" / "catalog-hook.json").read_text(encoding="utf-8"))
    return [
        ("exceptions sent as catalog", {"kind": "catalog", "document": exceptions}),
        ("catalog sent as exceptions", {"kind": "exceptions", "document": catalog}),
        ("no kind", {"document": catalog}),
        ("unknown kind", {"kind": ["catalog"], "document": catalog}),
        ("unknown event field", {"kind": "catalog", "document": catalog, "force": True}),
        ("not an object", ["catalog"]),
        ("all invalid", {"kind": "catalog", "document": catalog | {"records": [{"id": "x"}, 7]}}),
        ("empty catalog", {"kind": "catalog", "document": catalog | {"records": []}}),
        ("too big", {"kind": "catalog", "document": catalog | {"records": ["x" * MAX_EVENT_BYTES]}}),
        ("marked as sample", {"kind": "catalog", "document": marked}),
        ("unknown envelope field", {"kind": "catalog", "document": catalog | {"note": "x"}}),
        ("old version", {"kind": "catalog", "document": catalog | {"schema_version": "0.2"}}),
        ("no date", {"kind": "exceptions", "document": {k: v for k, v in exceptions.items() if k != "published_at"}}),
        ("hook exceptions", {"kind": "exceptions", "document": envelope("exceptions", "hook")}),
        ("no valid exception", {"kind": "exceptions", "document": exceptions | {"records": [{"control_id": "x"}]}}),
        ("records not a list", {"kind": "catalog", "document": catalog | {"records": {}}}),
    ]


@pytest.mark.parametrize(("name", "event"), rejected_events(), ids=[name for name, _ in rejected_events()])
def test_a_wrong_document_is_rejected_and_nothing_is_written(name: str, event: object) -> None:
    message = rejection(Store(), event)

    assert message and "SC-AWS" not in message


def test_invalid_records_are_left_out_and_counted_without_their_content(capsys: pytest.CaptureFixture[str]) -> None:
    store = Store()
    build_publish({"DATA_BUCKET": "example-bucket"}, store)  # configures the logs
    document = envelope("exceptions", "checkov")
    valid = len(document["records"])
    document["records"].append(document["records"][0] | {"expires_on": "not-a-date", "reason": "secret words"})

    answer = send(store, "exceptions", document)

    assert answer["records_left_out"] == 1 and answer["left_out_positions"] == [valid + 1]
    assert store.document(EXCEPTIONS_KEY)["records_left_out"] == 1
    logs = capsys.readouterr().out
    assert "record_left_out" in logs and "secret words" not in logs and "SC-AWS" not in logs + json.dumps(answer)
    send(store, "exceptions", document | {"records": []})
    assert store.document(EXCEPTIONS_KEY)["records"] == []


@pytest.mark.parametrize(
    "change",
    [
        {"security_hub": {"control": "S3.99", "severity": "LOW"}},
        {"resources": {"cloudformation": {"type": "AWS::X::Y", "logical_id": "A", "required_properties": []}}},
    ],
)
def test_one_id_with_a_different_control_fails_names_the_id_and_keeps_the_catalog(change: dict[str, Any]) -> None:
    store = Store()
    hook = one_record("hook")
    send(store, "catalog", hook)
    control_id = hook["records"][0]["id"]

    assert control_id in rejection(store, {"kind": "catalog", "document": one_record("checkov", **change)})
    twice = one_record("checkov")
    twice["records"].append(copy.deepcopy(twice["records"][0]) | change)
    assert control_id in rejection(Store(), {"kind": "catalog", "document": twice})


def test_a_changed_title_warns_and_a_repeated_record_is_left_out() -> None:
    store = Store()
    send(store, "catalog", one_record("hook"))
    document = one_record("checkov", title="Another title")
    document["records"] *= 2

    answer = send(store, "catalog", document)

    assert answer["records"] == 1 and answer["left_out_positions"] == [2]
    assert document["records"][0]["id"] in answer["warnings"][0]


def test_two_publications_at_the_same_time_leave_both_sources_complete() -> None:
    store = Store()
    store.meet = threading.Barrier(2)
    documents = [envelope("catalog", "hook"), envelope("catalog", "checkov")]
    threads = [threading.Thread(target=send, args=(store, "catalog", document)) for document in documents]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join(timeout=10)

    stored = store.document(CATALOG_KEY)["sources"]
    assert store.conflicts == 1 and store.writes == 2
    assert [stored[item["source"]]["records"] for item in documents] == [item["records"] for item in documents]


class Always(Store):
    def write_if_unchanged(self, key: str, body: bytes, version: str | None) -> None:
        self.conflicts += 1
        raise WriteConflictError


def test_endless_conflicts_stop_after_the_last_attempt() -> None:
    store = Always()

    rejection(store, {"kind": "catalog", "document": envelope("catalog", "hook")})

    assert store.conflicts == MAX_WRITE_ATTEMPTS


class Down(Store):
    def read(self, key: str) -> StoredDocument | None:
        raise StoreUnavailableError("AccessDenied")


@pytest.mark.parametrize("body", [None, b"not json", b"[]", b'{"sources": {"other": {"records": []}}}'])
def test_a_catalog_that_cannot_be_read_is_never_overwritten(body: bytes | None) -> None:
    store = Down() if body is None else Store()
    if body is not None:
        store.replace(CATALOG_KEY, body)

    rejection(store, {"kind": "catalog", "document": envelope("catalog", "hook")})


def test_without_its_bucket_the_function_publishes_nothing() -> None:
    store = Store()

    with pytest.raises(PublicationRejectedError, match="configuration"):
        build_publish({}, store)({"kind": "catalog", "document": envelope("catalog", "hook")})
    assert not store.objects


def test_the_handler_without_configuration_rejects(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("DATA_BUCKET", raising=False)
    handler = importlib.reload(importlib.import_module("services.publish.handler"))

    with pytest.raises(PublicationRejectedError, match="configuration"):
        handler.lambda_handler({}, None)


def logged(store: Store, event: object, capsys: pytest.CaptureFixture[str]) -> tuple[str, str]:
    """The message and the logs of a rejection."""
    build_publish({"DATA_BUCKET": "example-bucket"}, store)  # configures the logs
    message = rejection(store, event)
    return message, capsys.readouterr().out


@pytest.mark.parametrize(("kind", "other"), [("catalog", "exceptions"), ("exceptions", "catalog")])
def test_one_record_of_the_other_kind_rejects_the_valid_ones_too(kind: str, other: str) -> None:
    document = envelope(kind, "checkov")
    document["records"].append(envelope(other, "checkov")["records"][0])

    message = rejection(Store(), {"kind": kind, "document": document})

    assert message == f"fields of the other kind in the records at: {len(document['records'])}"


def test_a_valid_document_that_is_too_big_is_rejected_for_its_size() -> None:
    document = envelope("exceptions", "checkov")
    document["records"] = [document["records"][0] | {"reason": "x" * MAX_EVENT_BYTES}]

    assert "6 MB" in rejection(Store(), {"kind": "exceptions", "document": document})


def test_a_rejected_exceptions_document_leaves_no_content_behind(capsys: pytest.CaptureFixture[str]) -> None:
    document = envelope("exceptions", "checkov")
    private = {"control_id": "SC-AWS-HIDDEN-001", "repo": "hidden-org/hidden-repo", "reason": "hidden words"}
    document["records"] = [document["records"][0] | private | {"expires_on": "never"}]

    message, logs = logged(Store(), {"kind": "exceptions", "document": document}, capsys)

    assert "hidden" not in (message + logs).lower()
    line = next(json.loads(item) for item in logs.splitlines() if "record_left_out" in item)
    assert (line["kind"], line["source"], line["reason"]) == (
        "exceptions",
        "checkov",
        "record 1: invalid field: expires_on",
    )


class Broken(Store):
    def replace(self, key: str, body: bytes) -> None:
        raise RuntimeError("secret words")


def test_an_unexpected_error_is_reduced_to_its_type(capsys: pytest.CaptureFixture[str]) -> None:
    event = {"kind": "exceptions", "document": envelope("exceptions", "checkov")}

    message, logs = logged(Broken(), event, capsys)

    assert message == "publication failed: RuntimeError" and "secret words" not in logs


def test_of_two_conflicting_publications_at_the_same_time_exactly_one_fails() -> None:
    store = Store()
    store.meet = threading.Barrier(2)
    documents = [one_record("hook"), one_record("checkov", security_hub={"control": "S3.99", "severity": "LOW"})]
    failures: list[PublicationRejectedError] = []

    def publish(document: dict[str, Any]) -> None:
        try:
            send(store, "catalog", document)
        except PublicationRejectedError as error:
            failures.append(error)

    threads = [threading.Thread(target=publish, args=(document,)) for document in documents]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join(timeout=10)

    assert len(failures) == 1 and documents[0]["records"][0]["id"] in str(failures[0])
    assert len(store.document(CATALOG_KEY)["sources"]) == 1 and store.writes == 1


def test_a_slow_store_stops_the_attempts_before_the_function_times_out() -> None:
    store = Always()
    seconds = iter(range(0, 100, 3))

    with pytest.raises(PublicationRejectedError, match="too slow"):
        Publish(store, lambda: next(seconds))("catalog", envelope("catalog", "hook"))

    assert store.conflicts == 1


@pytest.mark.parametrize("published_at", ["2026-13-01T12:00:00Z", "2026-02-30T12:00:00Z", "2026-01-15T25:00:00Z"])
def test_an_impossible_publication_date_is_rejected(published_at: str) -> None:
    document = envelope("catalog", "hook") | {"published_at": published_at}

    assert "published_at" in rejection(Store(), {"kind": "catalog", "document": document})
