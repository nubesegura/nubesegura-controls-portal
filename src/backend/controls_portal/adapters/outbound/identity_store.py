"""Live users and groups from the IAM Identity Center Identity Store."""

import logging
import time
from collections.abc import Callable, Sequence
from typing import Any

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError, HTTPClientError
from botocore.exceptions import ConnectionError as BotoConnectionError

from controls_portal.application.ports.identity import DirectoryUser
from controls_portal.domain.errors import IdentityUnavailableError

CONNECT_TIMEOUT_SECONDS = 0.5
READ_TIMEOUT_SECONDS = 1.0
ATTEMPTS_PER_CALL = 2
# For the whole lookup, so that the 15 seconds of the function leave room for our own 503.
LOOKUP_BUDGET_SECONDS = 6.0
_ATTEMPT_SECONDS = CONNECT_TIMEOUT_SECONDS + READ_TIMEOUT_SECONDS
_RETRYABLE_CODE = "InternalServerException"

_log = logging.getLogger("controls_portal.identity")


def create_client() -> Any:
    # The SDK does not retry: its backoff sleeps have no deadline. The adapter retries within the budget.
    config = Config(
        connect_timeout=CONNECT_TIMEOUT_SECONDS,
        read_timeout=READ_TIMEOUT_SECONDS,
        retries={"total_max_attempts": 1, "mode": "standard"},
    )
    return boto3.client("identitystore", config=config)


def _code(error: ClientError) -> str:
    return str(error.response.get("Error", {}).get("Code", "ClientError"))


def _user_not_found(error: ClientError) -> bool:
    # A store that does not exist is a failure of the service, not an unknown user.
    not_found = _code(error) == "ResourceNotFoundException"
    return not_found and dict(error.response).get("ResourceType") != "IDENTITY_STORE"


def _failure(error: BotoCoreError | ClientError) -> IdentityUnavailableError:
    return IdentityUnavailableError(_code(error) if isinstance(error, ClientError) else type(error).__name__)


def _status_problem(status: object) -> str:
    if status is None:
        return "status missing"
    return "disabled" if status == "DISABLED" else "status unknown"


class IdentityStoreDirectory:
    def __init__(
        self,
        client: Any,
        identity_store_id: str,
        clock: Callable[[], float] = time.monotonic,
        *,
        budget: float = LOOKUP_BUDGET_SECONDS,
    ) -> None:
        self._budget = budget
        self._client = client
        self._store = identity_store_id
        self._clock = clock

    def find_user(self, user_name: str, group_ids: Sequence[str]) -> DirectoryUser | None:
        deadline = self._clock() + self._budget
        identifier = {"UniqueAttribute": {"AttributePath": "userName", "AttributeValue": user_name}}
        try:
            user_id = self._call(deadline, self._client.get_user_id, AlternateIdentifier=identifier)["UserId"]
            user = self._call(deadline, self._client.describe_user, UserId=user_id)
        except ClientError as error:
            if _user_not_found(error):
                return None
            raise _failure(error) from error
        except BotoCoreError as error:
            raise _failure(error) from error
        name, status = user.get("UserName", ""), user.get("UserStatus")
        if status != "ENABLED":
            # A missing field locks everybody out, so it is an error and not a normal refusal.
            level = logging.ERROR if status is None else logging.WARNING
            _log.log(level, "user_not_enabled", extra={"reason": _status_problem(status)})
            return DirectoryUser(name, enabled=False)
        return DirectoryUser(name, enabled=True, group_ids=self._member_of(deadline, user_id, group_ids))

    def _member_of(self, deadline: float, user_id: str, group_ids: Sequence[str]) -> frozenset[str]:
        try:
            answer = self._call(
                deadline, self._client.is_member_in_groups, MemberId={"UserId": user_id}, GroupIds=list(group_ids)
            )
        except (BotoCoreError, ClientError) as error:
            raise _failure(error) from error
        found = {
            result.get("GroupId"): result["MembershipExists"]
            for result in answer["Results"]
            if isinstance(result.get("MembershipExists"), bool)
        }
        if found.keys() != set(group_ids):
            raise IdentityUnavailableError("IncompleteMembershipAnswer")
        return frozenset(group_id for group_id in group_ids if found[group_id])

    def _call(self, deadline: float, operation: Callable[..., Any], **parameters: Any) -> Any:
        """Call the store, again after a transient failure; no attempt starts if it could end too late."""
        failure: Exception = IdentityUnavailableError("DeadlineExceeded")
        for _ in range(ATTEMPTS_PER_CALL):
            if deadline - self._clock() < _ATTEMPT_SECONDS:
                break
            try:
                return operation(IdentityStoreId=self._store, **parameters)
            except (BotoConnectionError, HTTPClientError) as error:
                failure = error
            except ClientError as error:
                if _code(error) != _RETRYABLE_CODE:
                    raise
                failure = error
        raise failure
