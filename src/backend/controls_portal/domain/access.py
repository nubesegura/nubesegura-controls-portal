"""The access table of the portal: an explicit allow list of Identity Center groups."""

from collections.abc import Iterable
from enum import IntEnum


class Access(IntEnum):
    NONE = 0
    READER = 1
    ADMIN = 2


ADMIN_GROUP = "SecOps"
READER_GROUPS = ("Developer-DEV", "Developer-PR", "CloudOps-DEV", "CloudOps-PR", "FinOps", "Auditor")
LISTED_GROUPS = (ADMIN_GROUP, *READER_GROUPS)


def access_of(groups: Iterable[str]) -> Access:
    """Return the highest access among the groups; a group that is not listed gives none."""
    levels = {ADMIN_GROUP: Access.ADMIN} | dict.fromkeys(READER_GROUPS, Access.READER)
    return max((levels.get(group, Access.NONE) for group in groups), default=Access.NONE)
