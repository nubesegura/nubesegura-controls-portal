"""One data source of the portal: sample files or the real stores."""

from dataclasses import dataclass
from typing import Protocol


@dataclass(frozen=True)
class StoredEnvelope:
    """An envelope as the publication stored it, with the records that it left out then."""

    envelope: object
    records_left_out: int


class SourceReader(Protocol):
    @property
    def source(self) -> str:
        """`hook` or `checkov`."""

    def read(self) -> object:
        """Return the publication envelope of the contract, or a StoredEnvelope.

        Raise SourceUnavailableError when there is none.
        """
