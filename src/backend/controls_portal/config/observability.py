"""JSON logs made of a fixed set of fields, so that nothing else can reach them."""

import json
import logging
import sys
from datetime import UTC, datetime

FIELDS = ("route", "result", "sub", "reference", "kind", "source", "reason", "error")
THIRD_PARTY_LOGGERS = ("boto3", "botocore", "urllib3", "s3transfer")


class JsonLines(logging.Handler):
    def emit(self, record: logging.LogRecord) -> None:
        line = {
            "time": datetime.fromtimestamp(record.created, UTC).isoformat(),
            "level": record.levelname,
            "event": record.getMessage(),
        }
        line |= {name: record.__dict__[name] for name in FIELDS if record.__dict__.get(name) is not None}
        sys.stdout.write(json.dumps(line) + "\n")


def configure_logging(level: str) -> None:
    logger = logging.getLogger("controls_portal")
    logger.handlers = [JsonLines()]
    logger.propagate = False
    logger.setLevel(level)
    # The access record is required whatever the level of the rest.
    logging.getLogger("controls_portal.audit").setLevel(logging.INFO)
    for name in THIRD_PARTY_LOGGERS:
        logging.getLogger(name).setLevel(logging.WARNING)
