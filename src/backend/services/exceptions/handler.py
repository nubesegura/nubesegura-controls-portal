"""Entrypoint of the exceptions function."""

import os
from collections.abc import Mapping
from typing import Any

from controls_portal.config.security_exceptions import build_exceptions

_app = build_exceptions(os.environ)


def lambda_handler(event: Mapping[str, Any], context: object) -> dict[str, Any]:
    return _app(event)
