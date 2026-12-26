"""The place of a source that the deployment does not connect."""

from controls_portal.domain.errors import SourceNotConnectedError


class NotConnected:
    """A source reader that asks nothing of any store."""

    def __init__(self, source: str) -> None:
        self._source = source

    @property
    def source(self) -> str:
        return self._source

    def read(self) -> object:
        raise SourceNotConnectedError("NotConnected")
