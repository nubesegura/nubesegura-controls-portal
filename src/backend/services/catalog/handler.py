"""Entrypoint of the catalog function."""

import os
from collections.abc import Mapping
from typing import Any

from controls_portal.config.catalog import build_catalog

_app = build_catalog(os.environ)


def lambda_handler(event: Mapping[str, Any], context: object) -> dict[str, Any]:
    return _app(event)
