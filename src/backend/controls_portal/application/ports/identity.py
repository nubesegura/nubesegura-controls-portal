"""Where the live groups of a user come from."""

from collections.abc import Sequence
from dataclasses import dataclass, field
from typing import Protocol


@dataclass(frozen=True)
class DirectoryUser:
    user_name: str
    enabled: bool
    group_ids: frozenset[str] = field(default_factory=frozenset)


class IdentityDirectory(Protocol):
    def find_user(self, user_name: str, group_ids: Sequence[str]) -> DirectoryUser | None:
        """Return the user with the groups, among the given ones, that hold them.

        Raise IdentityUnavailableError when the directory cannot answer.
        """
