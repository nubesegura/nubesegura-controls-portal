"""Entrypoint of the publication function."""

import os
from typing import Any

from controls_portal.config.publish import build_publish

_app = build_publish(os.environ)


def lambda_handler(event: object, context: object) -> dict[str, Any]:
    return _app(event)
