"""Sample exceptions, with expiry dates computed when loaded so that they do not get old."""

from collections.abc import Callable
from datetime import date, timedelta
from pathlib import Path

from controls_portal.adapters.outbound.sample_documents import SampleDocument


class SampleExceptions(SampleDocument):
    def __init__(self, source: str, path: Path, today: Callable[[], date]) -> None:
        super().__init__(source, path)
        self._today = today

    def read(self) -> object:
        document = super().read()
        if isinstance(document, dict) and isinstance(records := document.get("records"), list):
            for record in records:
                self._set_expiry(record)
        return document

    def _set_expiry(self, record: object) -> None:
        """Replace the offset by a date; a bad offset stays, so the record is rejected."""
        if not isinstance(record, dict) or type(record.get("expires_in_days")) is not int:
            return
        try:
            expires_on = self._today() + timedelta(days=record["expires_in_days"])
        except OverflowError:
            return
        del record["expires_in_days"]
        record["expires_on"] = expires_on.isoformat()
