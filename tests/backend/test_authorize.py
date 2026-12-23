"""Access table of the constitution and the cache of the decisions."""

import pytest
from conftest import GROUP_IDS, Directory

from controls_portal.application.use_cases.authorize import CACHE_SECONDS, Authorizer
from controls_portal.domain.access import Access
from controls_portal.domain.errors import IdentityUnavailableError


class Clock:
    now = 0.0

    def __call__(self) -> float:
        return self.now


@pytest.mark.parametrize(
    ("groups", "expected"),
    [
        (["SecOps"], Access.ADMIN),
        (["Developer-DEV"], Access.READER),
        (["Developer-PR"], Access.READER),
        (["CloudOps-DEV"], Access.READER),
        (["CloudOps-PR"], Access.READER),
        (["FinOps"], Access.READER),
        (["Auditor"], Access.READER),
        ([], Access.NONE),
        (["Not-Listed"], Access.NONE),
        (["Auditor", "SecOps", "Not-Listed"], Access.ADMIN),
    ],
)
def test_access_of_the_groups(groups: list[str], expected: Access) -> None:
    assert Authorizer(Directory(ana=groups), GROUP_IDS, Clock()).access("ana") == expected


def test_unknown_disabled_and_differently_cased_users_get_nothing() -> None:
    directory = Directory(ana=["SecOps"], bob=["SecOps"])
    directory.disabled.add("bob")
    authorizer = Authorizer(directory, GROUP_IDS, Clock())

    assert [authorizer.access(name) for name in ("eve", "bob", "Ana")] == [Access.NONE] * 3
    assert authorizer.access("ana") == Access.ADMIN


def test_decisions_are_cached_for_five_minutes_also_the_negative_ones() -> None:
    directory, clock = Directory(ana=["SecOps"]), Clock()
    authorizer = Authorizer(directory, GROUP_IDS, clock)
    authorizer.access("ana")
    authorizer.access("eve")
    directory.users = {"ana": [], "eve": ["SecOps"]}

    clock.now = CACHE_SECONDS - 1
    assert (authorizer.access("ana"), authorizer.access("eve")) == (Access.ADMIN, Access.NONE)
    clock.now = CACHE_SECONDS
    assert (authorizer.access("ana"), authorizer.access("eve")) == (Access.NONE, Access.ADMIN)


def test_a_clock_that_goes_back_does_not_keep_an_entry() -> None:
    directory, clock = Directory(ana=["SecOps"]), Clock()
    authorizer = Authorizer(directory, GROUP_IDS, clock)
    authorizer.access("ana")
    clock.now = -1
    authorizer.access("ana")

    assert directory.lookups == 2


def test_the_cache_is_bounded() -> None:
    directory = Directory(ana=[], bob=[])
    authorizer = Authorizer(directory, GROUP_IDS, Clock(), max_entries=1)
    for name in ("ana", "bob", "ana"):
        authorizer.access(name)

    assert directory.lookups == 3


def test_a_failure_is_not_cached() -> None:
    directory = Directory(ana=["SecOps"])
    authorizer = Authorizer(directory, GROUP_IDS, Clock())
    directory.down = True
    with pytest.raises(IdentityUnavailableError):
        authorizer.access("ana")
    directory.down = False

    assert authorizer.access("ana") == Access.ADMIN
