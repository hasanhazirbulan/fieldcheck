# FieldCheck

A SwiftUI iPhone app for completing one equipment safety inspection, even when
the API is unreachable. Every edit is saved on the device. A failed check
requires a note before submission.

## Project retrospective

**Problem.** Safety checklists must survive loss of connectivity.

**Engineering decision & trade-off.** Persist every edit and pending submission with a stable UUID; enforce unique IDs on server retries.

**What changed / evidence.** The documented simulator test restored the failure note after relaunch and produced one POST and one SQLite row. No field deployment.

**What I would do differently today.** Add multi-inspection storage, conflict handling and background sync; test recovery on physical devices.


## Quick demo

![Simulator demo: save an inspection offline, close and reopen FieldCheck, then reconnect and sync](docs/offline-sync.gif)

With FastAPI stopped, the technician submits a checklist with one failed
item and an issue note. After the app closes and reopens, the checklist and
**Pending sync** status are still there. Once FastAPI starts, the app shows
**Submitted**. The recorded test verified one POST and one SQLite row with
the original failure note.

## How I built it

1. **Build the checklist in SwiftUI.** Three equipment checks share a single
   inspection model. A failed check requires a note before submission.
2. **Save every edit locally.** An atomic JSON file preserves the draft,
   checklist answers, and submission ID across app launches.
3. **Queue submissions before sending.** The app saves the pending state
   before making a network request. While in the foreground, it retries
   pending submissions until the server acknowledges them.
4. **Make retries safe on the backend.** FastAPI validates the submitted
   checklist. A unique SQLite key makes identical retries return the same
   receipt, even when requests arrive concurrently.
5. **Test the failure cases.** Swift and Python tests cover draft recovery,
   lost responses, and duplicate requests. An Xcode UI test runs the full
   offline-to-online workflow against the real FastAPI server.

## Run the MVP

Requirements are Xcode with Swift 6 and an iOS 17 or later simulator, plus
Python 3.12 for the backend. From the project folder:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r backend/requirements-dev.txt
.venv/bin/python -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```

Open `FieldCheck.xcodeproj` and run the **FieldCheck** scheme on an iPhone
simulator. The app uses the Mac's local API at `http://127.0.0.1:8000`.
[Interactive API docs](http://127.0.0.1:8000/docs)

## Try an offline submission

1. Run the app with the API stopped and tap **Start inspection** on the HP-01 overview.
2. Open each check, record **Pass** or **Fail**, then move to the next check. Add a note for the failed check.
3. Tap **Submit inspection**. The app displays **Pending sync**.
4. Close and reopen FieldCheck. The answers and pending state are restored.
5. Start the API. The app retries while in the foreground and displays
   **Submitted** when the server acknowledges the inspection.

This MVP holds one inspection per app installation. For a fresh demo, remove
FieldCheck from the simulator and run it again.

## How syncing works

- The app stores the inspection as an atomic JSON file in Application
  Support. It writes the pending state before sending anything to the API.
- Each inspection keeps the same UUID across retries and app relaunches.
  `POST /submissions` returns 201 for a new submission, 200 for an identical
  retry, or 409 when an existing ID is reused with different answers.
- FastAPI checks that all three answers are present and each failed item has
  an explanation. SQLite enforces a unique submission ID, including when
  requests arrive at the same time.

The API is configured for this single-user simulator demo. Set
`FIELDCHECK_DB` to use a separate SQLite database file.

## Automated tests

```sh
swift test
.venv/bin/python -m pytest -q
```

Swift tests cover reopening drafts, failed-check validation, and retrying with
the same ID after relaunch and a lost server response. API tests cover
validation, duplicate requests sent concurrently, and retrying after a server
restart. GitHub Actions is configured to run both suites and build the iOS app.

### iPhone simulator end-to-end test

With a booted iOS simulator, run:

```sh
xcrun simctl list devices booted
.venv/bin/python scripts/verify_simulator_sync.py <simulator-uuid>
```

The test uses its own local data and keeps FastAPI stopped until after the app
has saved, closed, and reopened the pending inspection. It then starts FastAPI,
waits for **Submitted** in the app, and checks that the API received exactly
one POST and saved exactly one row.

Verified on the iPhone 16 Pro simulator running iOS 18.5.
