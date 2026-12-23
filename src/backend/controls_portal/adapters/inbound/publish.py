"""The synchronous invocation of the publishers in and out.

A rejection is raised, so that the invocation reports a function error and the workflow of the publisher fails.
"""

import json
import logging
from collections.abc import Callable
from typing import Any

from controls_portal.application.use_cases.publish import Publication, Publish
from controls_portal.domain.errors import PublicationRejectedError, StoreUnavailableError

# The limit of a synchronous invocation.
MAX_EVENT_BYTES = 6 * 1024 * 1024
_ROUTE = "publish"

App = Callable[[object], dict[str, Any]]

_log = logging.getLogger("controls_portal.publish")


def _request(event: object) -> tuple[object, object]:
    text = json.dumps(event, ensure_ascii=False, separators=(",", ":"))
    if len(text.encode("utf-8", "surrogatepass")) > MAX_EVENT_BYTES:
        raise PublicationRejectedError("the request is larger than 6 MB")
    if not isinstance(event, dict) or event.keys() - {"kind", "document"}:
        raise PublicationRejectedError("the request has only kind and document")
    return event.get("kind"), event.get("document")


def _log_left_out(kind: str | None, source: str | None, reasons: list[str]) -> None:
    for reason in reasons:
        _log.warning("record_left_out", extra={"kind": kind, "source": source, "reason": reason})


def _answer(publication: Publication) -> dict[str, Any]:
    _log_left_out(
        publication.kind, publication.source, [f"record {n}: {reason}" for n, reason in publication.left_out.items()]
    )
    warnings = []
    if publication.changed_texts:
        warnings.append(f"texts differ from the other source: {', '.join(publication.changed_texts)}")
        _log.warning("texts_differ", extra={"source": publication.source, "reason": warnings[0]})
    _log.info("published", extra={"route": _ROUTE, "result": "ok", "source": publication.source})
    return {
        "status": "published",
        "kind": publication.kind,
        "source": publication.source,
        "records": publication.records,
        "records_left_out": len(publication.left_out),
        "left_out_positions": list(publication.left_out),
        "warnings": warnings,
    }


def reject(message: str, kind: str | None = None, source: str | None = None) -> PublicationRejectedError:
    """Log a rejection and build the error to raise, without the chain of its cause."""
    _log.error("publication_rejected", extra={"route": _ROUTE, "kind": kind, "source": source, "reason": message})
    return PublicationRejectedError(message)


def publish_app(publish: Publish) -> App:
    def app(event: object) -> dict[str, Any]:
        try:
            return _answer(publish(*_request(event)))
        except PublicationRejectedError as error:
            _log_left_out(error.kind, error.source, list(error.reasons))
            raise reject(str(error), error.kind, error.source) from None
        except StoreUnavailableError as error:
            raise reject(f"the store failed: {error}") from None
        except Exception as error:
            # Only the type: the message of an unexpected error can quote the document.
            raise reject(f"publication failed: {type(error).__name__}") from None

    return app
