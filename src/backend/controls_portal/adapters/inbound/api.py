"""HTTP API (payload 2.0) in and out: identity, authorization, answers and the access record."""

import base64
import gzip
import json
import logging
import uuid
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from typing import Any

from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.load_source import LoadedSource
from controls_portal.domain.access import Access
from controls_portal.domain.errors import IdentityUnavailableError

PROVIDER_PREFIX = "IdentityCenter_"
# The only kind of JWT that carries the user name.
REQUIRED_USE = "id"

Response = dict[str, Any]
App = Callable[[Mapping[str, Any]], Response]

_access_log = logging.getLogger("controls_portal.audit")
_log = logging.getLogger("controls_portal.api")

_ERRORS = {401: "unauthorized", 403: "forbidden", 500: "error", 503: "unavailable"}


@dataclass(frozen=True)
class Caller:
    sub: str
    user_name: str | None


def _answer(status: int, payload: Mapping[str, Any], *, compress: bool = False) -> Response:
    body = json.dumps(payload, separators=(",", ":"))
    headers = {"content-type": "application/json", "cache-control": "no-store"}
    if not compress:
        return {"statusCode": status, "headers": headers, "body": body, "isBase64Encoded": False}
    packed = base64.b64encode(gzip.compress(body.encode("utf-8"), mtime=0)).decode("ascii")
    headers["content-encoding"] = "gzip"
    return {"statusCode": status, "headers": headers, "body": packed, "isBase64Encoded": True}


def _reference(event: Mapping[str, Any]) -> str:
    context = event.get("requestContext")
    request_id = context.get("requestId") if isinstance(context, dict) else None
    return request_id if isinstance(request_id, str) and request_id else uuid.uuid4().hex


def _caller(event: Mapping[str, Any]) -> Caller | None:
    """Read the claims the JWT authorizer verified; nothing comes from headers, query or body."""
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
        sub, token_use = claims["sub"], claims["token_use"]
        name = claims.get("cognito:username")
    except KeyError, TypeError, AttributeError:
        return None
    if token_use != REQUIRED_USE or not isinstance(sub, str) or not sub:
        return None
    if not isinstance(name, str) or not name.startswith(PROVIDER_PREFIX):
        return Caller(sub, None)
    return Caller(sub, name.removeprefix(PROVIDER_PREFIX) or None)


def _record(route: str, result: str, reference: str, sub: str | None) -> None:
    _access_log.info("access", extra={"route": route, "result": result, "reference": reference, "sub": sub})


def refuse(route: str, status: int, event: Mapping[str, Any], sub: str | None = None) -> Response:
    """Answer an error. The body depends only on the status and the reference."""
    reference = _reference(event)
    _record(route, _ERRORS[status], reference, sub)
    return _answer(status, {"code": _ERRORS[status], "reference": reference})


def serve(
    event: Mapping[str, Any],
    *,
    route: str,
    authorizer: Authorizer,
    required: Access,
    produce: Callable[[Access], Mapping[str, Any]],
    compress: bool,
) -> Response:
    """Authorize first; `produce` is the only path to the data."""
    caller: Caller | None = None
    try:
        caller = _caller(event)
        if caller is None:
            return refuse(route, 401, event)
        access = Access.NONE if caller.user_name is None else authorizer.access(caller.user_name)
        if access < required:
            return refuse(route, 403, event, caller.sub)
        response = _answer(200, produce(access), compress=compress)
    except IdentityUnavailableError as error:
        _log.error("identity_unavailable", extra={"error": str(error), "reference": _reference(event)})
        return refuse(route, 503, event, caller.sub if caller else None)
    except Exception as error:
        # Only the type: the message of an unexpected error can quote the data.
        _log.error("unexpected_error", extra={"error": type(error).__name__, "reference": _reference(event)})
        return refuse(route, 500, event, caller.sub if caller else None)
    _record(route, "ok", _reference(event), caller.sub)
    return response


def source_states(loaded: list[LoadedSource]) -> list[dict[str, Any]]:
    """Describe the sources of an answer, and report the missing ones and the rejected records."""
    states = []
    for item in loaded:
        state = item.state
        if not state.available:
            # The metric filter of the failure alarm reads this event.
            _log.error("source_unavailable", extra={"source": state.source, "reason": item.unavailable_reason})
        for reason in item.left_out_reasons:
            _log.warning("record_left_out", extra={"source": state.source, "reason": reason})
        states.append(
            {
                "source": state.source,
                "status": "available" if state.available else "unavailable",
                "published_at": state.published_at,
                "records_left_out": state.records_left_out,
            }
        )
    return states
