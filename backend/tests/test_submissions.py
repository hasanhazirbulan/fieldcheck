from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from copy import deepcopy
import sqlite3
from uuid import uuid4

from fastapi.testclient import TestClient

from backend.main import create_app


def inspection():
    return {
        "id": str(uuid4()),
        "answers": {
            "guards": {"outcome": "passed"},
            "controls": {"outcome": "passed"},
            "leaks": {"outcome": "failed", "note": "Oil under the pump"},
        },
    }


def count(path):
    with closing(sqlite3.connect(path)) as db:
        return db.execute("SELECT count(*) FROM submissions").fetchone()[0]


def test_retry_after_api_restart_keeps_one_submission(tmp_path):
    path = tmp_path / "reviews.sqlite3"
    payload = inspection()
    with TestClient(create_app(path)) as client:
        first = client.post("/submissions", json=payload)
        assert first.status_code == 201
    with TestClient(create_app(path)) as client:
        replay = client.post("/submissions", json=payload)
        assert replay.status_code == 200
        assert first.json() == replay.json() == {"id": payload["id"]}
        changed = deepcopy(payload)
        changed["answers"]["leaks"]["note"] = "A different issue"
        assert client.post("/submissions", json=changed).status_code == 409
    assert count(path) == 1


def test_concurrent_retries_create_one_submission(tmp_path):
    path = tmp_path / "reviews.sqlite3"
    payload = inspection()
    with TestClient(create_app(path)) as client, ThreadPoolExecutor(4) as pool:
        responses = list(pool.map(lambda _: client.post("/submissions", json=payload), range(4)))
    assert sorted(response.status_code for response in responses) == [200, 200, 200, 201]
    assert count(path) == 1


def test_unanswered_check_and_missing_failure_note_are_rejected(tmp_path):
    path = tmp_path / "reviews.sqlite3"
    missing = inspection()
    del missing["answers"]["guards"]
    no_note = inspection()
    no_note["answers"]["leaks"]["note"] = "  "
    with TestClient(create_app(path)) as client:
        assert client.post("/submissions", json=missing).status_code == 422
        assert client.post("/submissions", json=no_note).status_code == 422
    assert count(path) == 0
