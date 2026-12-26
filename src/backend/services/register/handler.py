"""Entrypoint of the registration function."""

import os
from collections.abc import Mapping
from typing import Any

from controls_portal.config.register import build_register

_app = build_register(os.environ)


def lambda_handler(event: Mapping[str, Any], context: object) -> dict[str, Any]:
    return _app(event)
