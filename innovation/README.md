# Innovation: Runway Slot Control Room (Streamlit + Oracle)

**Student:** INEZA Lisa Gabrielle | **ID:** 28527 | **Course:** INSY 8311 (AUCA)
**Project:** Kigali Smart Airport: Runway Slot Scheduling and Conflict Prevention System

## What it does

A small web interface that connects live to the project PDB (`ineza_28527_runway_db`) and lets an
operator use the PL/SQL system without SQL\*Plus. The app has **no business logic of its own**. It
only reads views and tables, and every change goes through the `pkg_runway_mgmt` procedures. Double
booking, wake separation, runway status and the weekday/holiday DML rule are all enforced by the
database itself.

| Page | What you see / do | Database objects used |
|---|---|---|
| **Live dashboard** | Flights, late share, cancellations, active slots, flagged requests and denied changes, with day and airline filters. Re-reads the PDB every 30 seconds | `flight_schedules`, `slot_requests`, `vw_slot_timeline`, `runways`, `dml_audit_log` |
| **Runway timeline** | Pick a day and runways. KPI tiles (slots, overrides, conflicts, average shift), a Gantt chart of slots per runway coloured by wake category (H/M/L, black outline = override), the slot table, and a daily runway summary | `vw_slot_timeline`, `vw_conflict_alerts`, `vw_daily_runway_summary`, `runways` |
| **Slot request** | Choose the acting user (from `system_users`) and a flight with no active slot, then set the requested time. **Submit & allocate** calls `submit_request` and then `assign_slot`. ATC/manager users can re-run `assign_slot` on FLAGGED/PENDING requests with override or a max shift of up to 120 min. Any live request can be cancelled with `cancel_slot` | `pkg_runway_mgmt`, `flight_schedules`, `slot_requests`, `runway_slots` |
| **Conflict alerts** | Flagged and rejected requests, filtered by date range, status and text | `vw_conflict_alerts` |
| **Audit & security** | The latest 200 slot audit events, ALLOWED/DENIED DML counts per day and DB user (bar chart), the raw DML audit log, and the public holiday list | `slot_audit_logs`, `dml_audit_log`, `holidays` |

The header shows the PDB and DB user the app is connected to
(`SELECT SYS_CONTEXT('USERENV','CON_NAME'), USER FROM dual`).

The data is historical (JFK departures, **1–7 July 2013**), so every date picker defaults to that week.

## Tools and versions

| Tool | Version tested |
|---|---|
| Oracle Database | 23ai (Free, container), PDB `ineza_28527_runway_db` |
| Python | 3.13 |
| Streamlit | 1.68 |
| python-oracledb | 3.x / 26.x, **thin mode** (no Oracle Client install needed) |
| pandas | 3.1 |
| Altair | 6.x |

## Connecting to the PDB

The settings are read from **environment variables first**, then from `.streamlit/secrets.toml`:

| Variable | Default | Notes |
|---|---|---|
| `ORACLE_USER` | `ineza_admin` | schema owner |
| `ORACLE_PASSWORD` | *(none)* | never hard-coded; asked for on the sign-in screen if not set |
| `ORACLE_DSN` | `localhost:1521/ineza_28527_runway_db` | `host:port/service_name` |

If no password is configured, the app shows a sign-in screen. The password typed there is used only to
connect and is not saved. To skip that screen, use one of these options.

Option A, environment variables:

```bash
export ORACLE_USER=ineza_admin
export ORACLE_PASSWORD='<your_password>'
export ORACLE_DSN='localhost:1521/ineza_28527_runway_db'   # e.g. localhost:15210/... for a Docker port mapping
```

Option B, a secrets file (git-ignored):

```bash
cp .streamlit/secrets.toml.example .streamlit/secrets.toml
# then edit .streamlit/secrets.toml and replace <your_password>
```

## How to run

```bash
cd innovation
python3 -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt
export ORACLE_PASSWORD='<your_password>'   # plus ORACLE_DSN if not the default
streamlit run app.py
```

Then open http://localhost:8501.

Prerequisites: the Phase IV scripts must be run (tables and views), as well as Phase V/VI
(`pkg_runway_mgmt`, triggers, `holidays`, `dml_audit_log`). If a Phase VI object does not exist yet,
the app still loads. The page shows an info message instead of an error (ORA-00942/ORA-04043 are
caught).

## Demo script

1. **Runway timeline**: choose 2013-07-01 and look at the Gantt chart and KPI tiles.
2. **Slot request → Manage requests**: cancel one approved request (`cancel_slot`). This frees the flight.
3. **Slot request → New request**: choose that flight and click **Submit & allocate**. The result
   (APPROVED / FLAGGED / REJECTED) and the allocated slot are shown.
4. As an `atc_*` user, re-run allocation on a FLAGGED request with *Override* or *Max shift 120*.
5. Repeat any change on a **weekday or public holiday**. The Phase VI trigger raises **ORA-20200**,
   the app shows the denial in red and rolls back, and the attempt appears as DENIED on
   **Audit & security**.

## Security notes

- **Bind variables everywhere.** Every SQL statement in `db.py` uses `:name` binds, and every
  procedure call uses `cursor.callproc` with bound arguments (`cursor.var` for OUT / IN OUT). User
  input is never concatenated or formatted into SQL text, which protects against SQL injection.
  Text filters (runway, flight, reason) run in pandas on rows that were already fetched.
- **No direct table writes.** The app runs only `SELECT` statements and calls to `pkg_runway_mgmt`.
  The procedures do not commit: the app calls `commit()` after success and `rollback()` on any error.
- **The app cannot bypass the rules.** It connects as a normal database session, so the same
  constraints, triggers (`trg_runway_slots_rules`, audit triggers, the Phase VI weekday/holiday
  guard) and package checks apply as in SQL\*Plus. A denied change (ORA-20200) is rolled back and
  still audited, because the audit insert is an autonomous transaction.
- **No secrets in the repository.** The password has no default and comes only from the environment
  or `.streamlit/secrets.toml`, which `innovation/.gitignore` excludes (as it does `.venv/`). Only
  `secrets.toml.example` with placeholders is committed.
- Oracle error messages (ORA-20101 … ORA-20107, ORA-20200) are shown to the user in clear text. The
  PL/SQL stack lines (ORA-06512) are hidden.

## Screenshots

Add real screenshots of the running app under `innovation/screenshots/`:

| File | Content |
|---|---|
| `01_header_connection.png` | Header showing the connected PDB `INEZA_28527_RUNWAY_DB` and user |
| `02_runway_timeline.png` | Runway timeline: KPI tiles and Gantt chart for 2013-07-01 |
| `03_slot_request_approved.png` | Submit & allocate result (APPROVED with slot) |
| `04_slot_request_flagged_override.png` | ATC re-running assign_slot with override / max shift 120 |
| `05_dml_denied_ora20200.png` | Red ORA-20200 "denied" message on a weekday or holiday |
| `06_conflict_alerts.png` | Conflict alerts page with filters |
| `07_audit_security.png` | Audit page: ALLOWED/DENIED chart, slot audit log, holidays |
