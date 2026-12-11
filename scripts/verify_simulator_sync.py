"""Exercise the app with the real API starting only after its offline relaunch."""
from contextlib import closing
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import socket
import sqlite3
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Thread
from time import monotonic, sleep
from urllib.error import URLError
from urllib.request import urlopen


def verify(device: str) -> None:
    with socket.socket() as reservation:
        reservation.bind(("127.0.0.1", 18447))
    with TemporaryDirectory(prefix="fieldcheck-ui-") as temporary:
        db = Path(temporary) / "inspections.sqlite3"
        log = Path(temporary) / "api.log"
        api = None

        class Control(BaseHTTPRequestHandler):
            def do_POST(self):
                nonlocal api
                if self.path != "/reconnect" or api is not None:
                    self.send_error(409)
                    return
                with log.open("wb") as output:
                    api = subprocess.Popen(
                        [sys.executable, "-m", "uvicorn", "backend.main:app",
                         "--host", "127.0.0.1", "--port", "18447"],
                        env={**os.environ, "FIELDCHECK_DB": str(db)},
                        stdout=output, stderr=subprocess.STDOUT,
                    )
                deadline = monotonic() + 10
                while monotonic() < deadline and api.poll() is None:
                    try:
                        with urlopen("http://127.0.0.1:18447/openapi.json", timeout=1):
                            self.send_response(204)
                            self.end_headers()
                            return
                    except URLError:
                        sleep(0.1)
                self.send_error(503, "FastAPI did not start")

        with HTTPServer(("127.0.0.1", 18448), Control) as control:
            thread = Thread(target=control.serve_forever, daemon=True)
            thread.start()
            try:
                subprocess.run(
                    ["xcodebuild", "-project", "FieldCheck.xcodeproj", "-scheme", "FieldCheck",
                     "-destination", f"platform=iOS Simulator,id={device}",
                     "-derivedDataPath", "DerivedData", "-parallel-testing-enabled", "NO",
                     "CODE_SIGN_IDENTITY=-", "test"],
                    check=True, timeout=480,
                )
                with closing(sqlite3.connect(f"{db.as_uri()}?mode=ro", uri=True)) as connection:
                    rows = connection.execute("SELECT payload FROM submissions").fetchall()
                count = len(rows)
                attempts = log.read_text().count('"POST /submissions HTTP/')
                if count != 1 or attempts != 1:
                    raise RuntimeError(f"Expected one POST and one submission. Got {attempts} and {count}.")
                answers = json.loads(rows[0][0])
                if answers["leaks"] != {"outcome": "failed", "note": "Oil under the pump"}:
                    raise RuntimeError("The API did not save the failed check and its note.")
                print("Verified one POST and one saved inspection with its failure note.")
            finally:
                control.shutdown()
                thread.join()
                if api is not None:
                    api.terminate()
                    api.wait(timeout=10)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python scripts/verify_simulator_sync.py <simulator UUID>")
    verify(sys.argv[1])
