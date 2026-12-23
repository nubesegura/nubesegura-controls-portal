"""The Identity Store adapter against the stubbed service model."""

import json
from typing import Any

import boto3
import pytest
from botocore.exceptions import ReadTimeoutError
from botocore.stub import Stubber

from controls_portal.adapters.outbound.identity_store import (
    LOOKUP_BUDGET_SECONDS,
    IdentityStoreDirectory,
    create_client,
)
from controls_portal.config.observability import configure_logging
from controls_portal.domain.errors import IdentityUnavailableError

STORE = "d-0000000000"
USER = {
    "UserId": "u-1",
    "UserArn": "arn:aws:identitystore:::user/00000000-0000-0000-0000-000000000000",
    "IdentityStoreId": STORE,
    "Revision": "1",
    "UserName": "ana",
}
GROUPS = ["g-1", "g-2"]
MEMBERSHIPS = [{"GroupId": "g-1", "MembershipExists": True}, {"GroupId": "g-2", "MembershipExists": False}]


@pytest.fixture
def client() -> Any:
    # The stubber answers before any request is signed or sent.
    return boto3.client("identitystore", region_name="us-east-2")


def add_user(stub: Stubber, **fields: str) -> None:
    stub.add_response("get_user_id", {name: USER[name] for name in ("UserId", "UserArn", "IdentityStoreId")})
    stub.add_response("describe_user", USER | fields)


def test_an_enabled_user_gets_the_groups_after_a_transient_failure(client: Any) -> None:
    with Stubber(client) as stub:
        stub.add_client_error("get_user_id", "InternalServerException")
        add_user(stub, UserStatus="ENABLED")
        stub.add_response("is_member_in_groups", {"Results": MEMBERSHIPS})

        user = IdentityStoreDirectory(client, STORE).find_user("ana", GROUPS)

        assert user is not None and (user.user_name, user.enabled, user.group_ids) == ("ana", True, frozenset({"g-1"}))


@pytest.mark.parametrize(
    ("fields", "reason"),
    [({}, "status missing"), ({"UserStatus": "DISABLED"}, "disabled"), ({"UserStatus": "OTHER"}, "status unknown")],
)
def test_only_an_enabled_status_opens_the_door(
    client: Any, fields: dict[str, str], reason: str, capsys: pytest.CaptureFixture[str]
) -> None:
    configure_logging("INFO")
    with Stubber(client) as stub:
        add_user(stub, **fields)

        user = IdentityStoreDirectory(client, STORE).find_user("ana", GROUPS)

    assert user is not None and (user.enabled, user.group_ids) == (False, frozenset())
    line = json.loads(capsys.readouterr().out)
    assert (line["event"], line["reason"]) == ("user_not_enabled", reason)
    assert "ana" not in line.values()


@pytest.mark.parametrize(
    ("code", "resource", "found_nothing"),
    [
        ("ResourceNotFoundException", "USER", True),
        ("ResourceNotFoundException", "IDENTITY_STORE", False),
        ("ThrottlingException", None, False),
    ],
)
def test_only_a_missing_user_is_an_answer(client: Any, code: str, resource: str | None, found_nothing: bool) -> None:
    with Stubber(client) as stub:
        stub.add_client_error("get_user_id", code, modeled_fields={"ResourceType": resource} if resource else None)
        directory = IdentityStoreDirectory(client, STORE)
        if found_nothing:
            assert directory.find_user("eve", GROUPS) is None
        else:
            with pytest.raises(IdentityUnavailableError, match=code):
                directory.find_user("eve", GROUPS)


@pytest.mark.parametrize("results", [MEMBERSHIPS[:1], [MEMBERSHIPS[0], {"GroupId": "g-2"}]])
def test_a_partial_group_answer_is_unavailable(client: Any, results: list[dict[str, Any]]) -> None:
    with Stubber(client) as stub:
        add_user(stub, UserStatus="ENABLED")
        stub.add_response("is_member_in_groups", {"Results": results})
        with pytest.raises(IdentityUnavailableError, match="Incomplete"):
            IdentityStoreDirectory(client, STORE).find_user("ana", GROUPS)


class SlowClient:
    """Every attempt lasts the longest the timeouts allow; the first of each call times out."""

    def __init__(self, seconds: float) -> None:
        self.now = 0.0
        self.attempts = 0
        self._seconds = seconds

    def __getattr__(self, operation: str) -> Any:
        def call(**_: object) -> dict[str, Any]:
            self.now += self._seconds
            self.attempts += 1
            if self.attempts % 2:
                raise ReadTimeoutError(endpoint_url="https://identitystore.invalid")
            return USER | {"UserStatus": "ENABLED", "Results": MEMBERSHIPS}

        return call


def test_a_slow_store_fails_within_the_budget(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-2")
    config = create_client().meta.config
    assert (config.connect_timeout, config.read_timeout, config.retries["total_max_attempts"]) == (0.5, 1.0, 1)
    slow = SlowClient(config.connect_timeout + config.read_timeout)

    with pytest.raises(IdentityUnavailableError):
        IdentityStoreDirectory(slow, STORE, clock=lambda: slow.now).find_user("ana", GROUPS)

    # Six attempts would take 9 seconds; the function has 10 and needs some to answer.
    assert slow.attempts == 4
    assert slow.now <= LOOKUP_BUDGET_SECONDS <= 7
