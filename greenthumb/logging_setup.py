from __future__ import annotations

import logging
from logging.handlers import RotatingFileHandler

from greenthumb.paths import LOG_DIR

LOG_FILE = LOG_DIR / "greenthumb.log"
# About a megabyte a file and three old ones kept: weeks of this planter's log.
LOG_MAX_BYTES = 1_000_000
LOG_BACKUPS = 3

# Requests polled on a timer, kept out of uvicorn's access log. The Controls tab
# reads the carriage position every second it is open, which buried every other
# request in the journal under a line per second.
QUIET_PATHS = ("/gantry/position",)


class _QuietPollFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        # uvicorn's access record carries (client, method, path, http version,
        # status) as its args; the path keeps any query string, hence endswith
        # on the part before it.
        args = record.args
        if isinstance(args, tuple) and len(args) >= 3:
            path = str(args[2]).split("?", 1)[0]
            return not path.endswith(QUIET_PATHS)
        return True


def setup_logging() -> logging.Logger:
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    # Added on every call, but only once: uvicorn configures this logger before
    # it imports the app, so a filter attached here survives.
    access = logging.getLogger("uvicorn.access")
    if not any(isinstance(f, _QuietPollFilter) for f in access.filters):
        access.addFilter(_QuietPollFilter())

    logger = logging.getLogger("greenthumb")
    logger.setLevel(logging.INFO)
    logger.propagate = False

    if logger.handlers:
        return logger

    # Rotated, so the log cannot grow until it fills the SD card, and so the
    # Logs tab -- which reads the file to show its last lines -- never has more
    # than LOG_MAX_BYTES to read.
    file_handler = RotatingFileHandler(
        LOG_FILE, maxBytes=LOG_MAX_BYTES, backupCount=LOG_BACKUPS, encoding="utf-8"
    )
    file_handler.setLevel(logging.INFO)
    # datefmt drops the ",mmm" logging appends to asctime by default. Nothing
    # here happens on a millisecond scale -- the control loop ticks once a
    # minute and a dose runs for tens of seconds -- so the digits were noise in
    # every line of the Logs tab.
    formatter = logging.Formatter(
        "%(asctime)s | %(levelname)s | %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )
    file_handler.setFormatter(formatter)
    logger.addHandler(file_handler)

    return logger


def read_recent_logs(lines: int = 200) -> list[str]:
    if not LOG_FILE.exists():
        return []

    with LOG_FILE.open("r", encoding="utf-8") as log_file:
        entries = log_file.readlines()

    return entries[-max(1, lines) :]


def read_all_logs() -> str:
    """Every line the planter still has, oldest first, for the Logs tab's
    export: the rotated files from the oldest (greenthumb.log.3) down, then the
    current one. At most about (LOG_BACKUPS + 1) * LOG_MAX_BYTES, a few MB.

    errors="replace", because one bad byte from a crash mid-write should not
    make the export of everything around it fail.
    """
    files = [LOG_FILE.with_name(f"{LOG_FILE.name}.{index}") for index in range(LOG_BACKUPS, 0, -1)]
    files.append(LOG_FILE)
    parts = []
    for path in files:
        if path.exists():
            parts.append(path.read_text(encoding="utf-8", errors="replace"))
    return "".join(parts)


def log_event(message: str, level: int = logging.INFO) -> None:
    logger = setup_logging()
    logger.log(level, message)
