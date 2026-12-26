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


def answer(status: int, payload: Mapping[str, Any], *, compress: bool = False) -> Response:
    body = json.dumps(payload, separators=(",", ":"))
    headers = {"content-type": "application/json", "cache-control": "no-store"}
    if not compress:
        return {"statusCode": status, "headers": headers, "body": body, "isBase64Encoded": False}
    packed = base64.b64encode(gzip.compress(body.encode("utf-8"), mtime=0)).decode("ascii")
    headers["content-encoding"] = "gzip"
    return {"statusCode": status, "headers": headers, "body": packed, "isBase64Encoded": True}


def reference_of(event: Mapping[str, Any]) -> str:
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
    reference = reference_of(event)
    _record(route, _ERRORS[status], reference, sub)
    return answer(status, {"code": _ERRORS[status], "reference": reference})


def guard(
    event: Mapping[str, Any],
    *,
    route: str,
    decide: Callable[[str], Access],
    required: Access,
    handle: Callable[[Caller, str, Access], tuple[str, Response]],
) -> Response:
    """Authorize first; `handle` is the only path to anything else, and names the result of the access record.

    It gets the caller, the user name and the access.
    """
    caller: Caller | None = None
    try:
        caller = _caller(event)
        if caller is None:
            return refuse(route, 401, event)
        access = Access.NONE if caller.user_name is None else decide(caller.user_name)
        if caller.user_name is None or access < required:
            return refuse(route, 403, event, caller.sub)
        result, response = handle(caller, caller.user_name, access)
    except IdentityUnavailableError as error:
        _log.error("identity_unavailable", extra={"error": str(error), "reference": reference_of(event)})
        return refuse(route, 503, event, caller.sub if caller else None)
    except Exception as error:
        # Only the type: the message of an unexpected error can quote the data.
        _log.error("unexpected_error", extra={"error": type(error).__name__, "reference": reference_of(event)})
        return refuse(route, 500, event, caller.sub if caller else None)
    _record(route, result, reference_of(event), caller.sub)
    return response


def serve(
    event: Mapping[str, Any],
    *,
    route: str,
    authorizer: Authorizer,
    required: Access,
    produce: Callable[[Access], Mapping[str, Any]],
    compress: bool,
) -> Response:
    """Answer a read; `produce` is the only path to the data."""

    def handle(_: Caller, __: str, access: Access) -> tuple[str, Response]:
        return "ok", answer(200, produce(access), compress=compress)

    return guard(event, route=route, decide=authorizer.access, required=required, handle=handle)


def source_states(loaded: list[LoadedSource]) -> list[dict[str, Any]]:
    """Describe the sources of an answer, and report the missing ones and the rejected records."""
    states = []
    for item in loaded:
        state = item.state
        if not state.connected:
            # Expected until the source is connected: no alarm reads this event.
            _log.warning("source_not_connected", extra={"source": state.source})
        elif not state.available:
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
