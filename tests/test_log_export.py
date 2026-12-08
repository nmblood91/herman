"""The Logs tab's export: every rotated file, oldest first, as a download."""

import sys
import tempfile
import types
from pathlib import Path

sys.modules["smbus2"] = types.ModuleType("smbus2")
sys.modules["spidev"] = types.ModuleType("spidev")

from greenthumb import logging_setup
from greenthumb.config import settings

# The app, with the automation stubbed: the export needs none of it. Imported
# before LOG_FILE is pointed at the temporary folder, because importing it opens
# the log's handler, and Windows will not delete a file that is still open.
from greenthumb.services import automation as automation_module

real_class = automation_module.GreenThumbAutomation
automation_module.GreenThumbAutomation = lambda *a, **k: types.SimpleNamespace()
try:
    from fastapi.testclient import TestClient
    from greenthumb import main
finally:
    automation_module.GreenThumbAutomation = real_class

with tempfile.TemporaryDirectory() as folder:
    log = Path(folder) / "greenthumb.log"
    real_file = logging_setup.LOG_FILE
    logging_setup.LOG_FILE = log
    try:
        assert logging_setup.read_all_logs() == "", "no log yet should export nothing"

        log.write_text("newest\n", encoding="utf-8")
        (Path(folder) / "greenthumb.log.1").write_text("middle\n", encoding="utf-8")
        # .2 missing, as after a rotation that never got that far.
        (Path(folder) / "greenthumb.log.3").write_bytes(b"oldest \xff\n")
        exported = logging_setup.read_all_logs()
        assert exported == "oldest \ufffd\nmiddle\nnewest\n", repr(exported)
        print("ok: the export joins the rotated files oldest first, past a gap and a bad byte")

        response = TestClient(main.app).get(f"{settings.api_prefix}/logs/export")
        assert response.status_code == 200, response.status_code
        assert response.text == exported, response.text
        disposition = response.headers["content-disposition"]
        assert disposition.startswith('attachment; filename="'), disposition
        assert disposition.endswith('.log"') and "-logs-" in disposition, disposition
        print("ok: /logs/export downloads the whole log as a named .log file")
    finally:
        logging_setup.LOG_FILE = real_file
