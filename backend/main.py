"""Submission API for the single FieldCheck equipment inspection."""
import json
import os
import sqlite3
from contextlib import asynccontextmanager, closing
from pathlib import Path
from typing import Literal
from uuid import UUID

from fastapi import FastAPI, HTTPException, Response
from pydantic import BaseModel, ConfigDict, model_validator

CHECK_IDS = {"guards", "controls", "leaks"}


class Answer(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    outcome: Literal["passed", "failed"]
    note: str = ""

    @model_validator(mode="after")
    def require_failure_note(self):
        if self.outcome == "failed" and not self.note:
            raise ValueError("Failed checks require an issue note")
        return self


class Submission(BaseModel):
    model_config = ConfigDict(extra="forbid")
    id: UUID
    answers: dict[str, Answer]

    @model_validator(mode="after")
    def require_complete_checklist(self):
        if self.answers.keys() != CHECK_IDS:
            raise ValueError("Submit an answer for each checklist item")
        return self


class Receipt(BaseModel):
    id: UUID


def create_app(db_path: Path) -> FastAPI:
    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        db_path.parent.mkdir(parents=True, exist_ok=True)
        with closing(sqlite3.connect(db_path)) as connection, connection:
            connection.execute(
                """CREATE TABLE IF NOT EXISTS submissions (
                    id TEXT PRIMARY KEY,
                    payload TEXT NOT NULL
                )"""
            )
        yield

    app = FastAPI(title="FieldCheck", lifespan=lifespan)

    @app.post("/submissions", status_code=201, response_model=Receipt,
              responses={200: {"model": Receipt}, 409: {"description": "Conflicting submission"}})
    def submit(submission: Submission, response: Response) -> Receipt:
        key = str(submission.id)
        payload = json.dumps(submission.model_dump(mode="json")["answers"], sort_keys=True)
        with closing(sqlite3.connect(db_path)) as connection, connection:
            inserted = connection.execute(
                "INSERT INTO submissions (id, payload) VALUES (?, ?) ON CONFLICT(id) DO NOTHING",
                (key, payload),
            )
            if inserted.rowcount == 0:
                saved, = connection.execute(
                    "SELECT payload FROM submissions WHERE id = ?", (key,)
                ).fetchone()
                if saved != payload:
                    raise HTTPException(409, "This ID is already used by a different submission")
                response.status_code = 200
        return Receipt(id=submission.id)

    return app


app = create_app(Path(os.environ.get("FIELDCHECK_DB", "fieldcheck.sqlite3")))
