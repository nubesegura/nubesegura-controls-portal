"""Decide the access of a user from the live groups, with a short bounded cache for the reads."""

from collections.abc import Callable, Mapping

from controls_portal.application.ports.identity import IdentityDirectory
from controls_portal.domain.access import Access, access_of

CACHE_SECONDS = 300
CACHE_ENTRIES = 1000


class Authorizer:
    def __init__(
        self,
        directory: IdentityDirectory,
        group_ids: Mapping[str, str],
        clock: Callable[[], float],
        max_entries: int = CACHE_ENTRIES,
    ) -> None:
        self._directory = directory
        self._groups = {group_id: name for name, group_id in group_ids.items()}
        self._clock = clock
        self._max_entries = max_entries
        self._cache: dict[str, tuple[float, Access]] = {}

    def access(self, user_name: str) -> Access:
        """Return the access of the exact user name. A failure of the directory is raised, never cached."""
        now = self._clock()
        cached = self._cache.get(user_name)
        # A clock that went back before the decision makes the entry useless, not longer.
        if cached is not None and cached[0] <= now < cached[0] + CACHE_SECONDS:
            return cached[1]
        access = self._decide(user_name)
        self._cache.pop(user_name, None)
        if len(self._cache) >= self._max_entries:
            del self._cache[next(iter(self._cache))]
        self._cache[user_name] = (now, access)
        return access

    def current_access(self, user_name: str) -> Access:
        """Return the access the directory gives now, without reading or keeping a decision."""
        return self._decide(user_name)

    def _decide(self, user_name: str) -> Access:
        user = self._directory.find_user(user_name, list(self._groups))
        # A directory that ignores case must not turn one user name into another.
        if user is None or not user.enabled or user.user_name != user_name:
            return Access.NONE
        return access_of(self._groups[group_id] for group_id in user.group_ids if group_id in self._groups)
