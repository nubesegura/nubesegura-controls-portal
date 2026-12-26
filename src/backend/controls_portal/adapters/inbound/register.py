"""`POST /api/exception-registrations`."""

import base64
import json
import logging
from collections.abc import Mapping
from typing import Any

from controls_portal.adapters.inbound.api import App, Caller, Response, answer, guard, reference_of
from controls_portal.application.use_cases.authorize import Authorizer
from controls_portal.application.use_cases.register import RegisterException
from controls_portal.domain.access import Access
from controls_portal.domain.errors import (
    CatalogUnavailableError,
    EngineNotConnectedError,
    InvalidRegistrationError,
    RegistrationUnavailableError,
)

ROUTE = "register"
MAX_BODY_BYTES = 8192

_log = logging.getLogger("controls_portal.register")


def _body_bytes(event: Mapping[str, Any]) -> bytes | None:
    """The body as it was sent, or None when it cannot be decoded."""
    text = event.get("body") or ""
    try:
        if event.get("isBase64Encoded"):
            return base64.b64decode(text, validate=True)
        return str(text).encode("utf-8", "surrogatepass")
    except ValueError:
        return None


def _json_object(event: Mapping[str, Any], raw: bytes | None) -> dict[str, Any]:
    headers = event.get("headers") or {}
    media_type = str(headers.get("content-type", "")).partition(";")[0].strip().lower()
    document = None
    if media_type == "application/json" and raw is not None:
        try:
            document = json.loads(raw.decode("utf-8"))
        except ValueError, RecursionError:
            document = None
    if not isinstance(document, dict):
        raise InvalidRegistrationError([("body", "invalid_json")])
    return document


def _error(status: int, code: str, reference: str, **details: Any) -> tuple[str, Response]:
    return code, answer(status, {"code": code, "reference": reference, **details})


def register_app(authorizer: Authorizer, register: RegisterException) -> App:
    def app(event: Mapping[str, Any]) -> Response:
        reference = reference_of(event)

        def handle(caller: Caller, user_name: str, _: Access) -> tuple[str, Response]:
            raw = _body_bytes(event)
            if raw is not None and len(raw) > MAX_BODY_BYTES:
                return _error(413, "too_large", reference)
            try:
                done = register(_json_object(event, raw), caller.sub, user_name, reference)
            except InvalidRegistrationError as error:
                errors = [{"field": field, "problem": problem} for field, problem in error.problems]
                return _error(400, "invalid_request", reference, errors=errors)
            except EngineNotConnectedError as error:
                _log.warning("source_not_connected", extra={"source": str(error), "reference": reference})
                return _error(503, "unavailable", reference)
            except CatalogUnavailableError as error:
                # The metric filter of the failure alarm reads this event.
                _log.error("source_unavailable", extra={"source": error.source, "reason": str(error)})
                return _error(503, "unavailable", reference)
            except RegistrationUnavailableError as error:
                _log.error("registration_unavailable", extra={"reason": str(error), "reference": reference})
                return _error(503, "unavailable", reference)
            if not done.audit_complete:
                _log.error("audit_failed", extra={"reference": reference})
            registration = done.registration
            payload = {
                "result": done.result,
                "engine": registration.engine,
                "control_id": registration.control_id,
                "expires_on": registration.expires_on,
                "reference": reference,
            }
            return done.result, answer(200, payload)

        # The groups are read at this moment: a decision stored by an earlier request is never used.
        return guard(event, route=ROUTE, decide=authorizer.current_access, required=Access.ADMIN, handle=handle)

    return app
