"""Environment variables of the functions, checked at cold start."""

import json
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path

from controls_portal.domain.access import LISTED_GROUPS

LOG_LEVELS = ("DEBUG", "INFO", "WARNING", "ERROR")
# A Lambda layer is mounted here.
DEFAULT_SAMPLES_DIR = "/opt"
# Which published documents each value of CONNECTED_SOURCES connects.
CONNECTED_SOURCES: Mapping[str, frozenset[str]] = {
    "none": frozenset(),
    "hook": frozenset({"hook"}),
    "checkov": frozenset({"checkov"}),
    "both": frozenset({"hook", "checkov"}),
}


class ConfigurationError(Exception):
    """A variable is missing or wrong. The message names it and never repeats its value."""


@dataclass(frozen=True)
class Settings:
    identity_store_id: str
    group_ids: Mapping[str, str]
    data_mode: str
    samples_dir: Path
    # The sources with their published documents. In the sample mode, all of them.
    connected_sources: frozenset[str]
    # Only in the real mode, and only the ones the function asks for.
    data_bucket: str = ""
    # Empty while the table of the hooks is not connected.
    exceptions_table: str = ""


def log_level(environ: Mapping[str, str]) -> str:
    level = environ.get("LOG_LEVEL", "INFO")
    return level if level in LOG_LEVELS else "INFO"


def _group_ids(text: str) -> dict[str, str]:
    try:
        groups = json.loads(text)
    except ValueError, RecursionError:
        groups = None
    complete = (
        isinstance(groups, dict)
        and groups.keys() == set(LISTED_GROUPS)
        and all(isinstance(value, str) and value for value in groups.values())
        and len(set(groups.values())) == len(groups)
    )
    if not complete:
        raise ConfigurationError("GROUP_IDS must map each listed group to its own ID")
    return dict(groups)


def load_settings(environ: Mapping[str, str], real_variables: Sequence[str] = ()) -> Settings:
    """`real_variables` are the ones the function needs to reach its real sources."""
    identity_store_id = environ.get("IDENTITY_STORE_ID", "")
    if not identity_store_id:
        raise ConfigurationError("IDENTITY_STORE_ID is missing")
    data_mode = environ.get("DATA_MODE", "")
    # One mode for all the sources, and no default: samples never stand in for real data.
    if data_mode not in ("sample", "real"):
        raise ConfigurationError("DATA_MODE must be sample or real")
    needed = real_variables if data_mode == "real" else ()
    missing = [name for name in needed if not environ.get(name)]
    if missing:
        raise ConfigurationError(f"{missing[0]} is missing")
    connected = CONNECTED_SOURCES["both"]
    real: dict[str, str] = {}
    if data_mode == "real":
        # No default either: a deployment says what it connects.
        value = environ.get("CONNECTED_SOURCES", "")
        if value not in CONNECTED_SOURCES:
            raise ConfigurationError(f"CONNECTED_SOURCES must be one of {', '.join(CONNECTED_SOURCES)}")
        connected = CONNECTED_SOURCES[value]
        real["exceptions_table"] = environ.get("EXCEPTIONS_TABLE", "")
    return Settings(
        identity_store_id,
        _group_ids(environ.get("GROUP_IDS", "")),
        data_mode,
        Path(environ.get("SAMPLES_DIR", DEFAULT_SAMPLES_DIR)),
        connected,
        **(real | {name.lower(): environ[name] for name in needed}),
    )
