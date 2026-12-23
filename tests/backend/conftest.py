"""In-memory directory, API events and environment of the backend tests."""

import base64
import gzip
import json
from collections.abc import Mapping, Sequence
from pathlib import Path
from typing import Any

import pytest

from controls_portal.application.ports.identity import DirectoryUser
from controls_portal.domain.access import LISTED_GROUPS
from controls_portal.domain.errors import IdentityUnavailableError

SAMPLES = Path(__file__).resolve().parents[2] / "samples"
GROUP_IDS = {name: f"id-{name}" for name in LISTED_GROUPS}


class Directory:
    """Users by exact name with their groups; `down` simulates a store that does not answer."""

    def __init__(self, **users: Sequence[str]) -> None:
        self.users: dict[str, Sequence[str]] = users
        self.disabled: set[str] = set()
        self.down = False
        self.lookups = 0

    def find_user(self, user_name: str, group_ids: Sequence[str]) -> DirectoryUser | None:
        if self.down:
            raise IdentityUnavailableError("ThrottlingException")
        self.lookups += 1
        # Like a store that ignores case, so the caller has to compare the names.
        found = next((name for name in self.users if name.lower() == user_name.lower()), None)
        if found is None:
            return None
        member_of = frozenset(f"id-{name}" for name in self.users[found]) & set(group_ids)
        return DirectoryUser(found, found not in self.disabled, member_of)


def event(user: str | None = "ana", **claims: str) -> dict[str, Any]:
    token = {"sub": "sub-1", "token_use": "id", "cognito:username": f"IdentityCenter_{user}"} | claims
    return {"requestContext": {"requestId": "ref-1", "authorizer": {"jwt": {"claims": token}}}}


def body(response: Mapping[str, Any]) -> dict[str, Any]:
    text = response["body"]
    if response["isBase64Encoded"]:
        text = gzip.decompress(base64.b64decode(text))
    payload: dict[str, Any] = json.loads(text)
    return payload


@pytest.fixture
def environ() -> dict[str, str]:
    return {
        "IDENTITY_STORE_ID": "d-0000000000",
        "GROUP_IDS": json.dumps(GROUP_IDS),
        "DATA_MODE": "sample",
        "SAMPLES_DIR": str(SAMPLES / "catalog"),
    }
