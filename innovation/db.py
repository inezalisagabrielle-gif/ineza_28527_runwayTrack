# =====================================================================
# Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
# Project : Kigali Smart Airport - Runway Slot Scheduling and
#           Conflict Prevention System
# File    : innovation/db.py
# Purpose : Oracle connection + helper functions for the Streamlit app.
#           The app NEVER writes tables directly: it only SELECTs from
#           views/tables and calls PL/SQL procedures in pkg_runway_mgmt,
#           so every business rule and trigger stays in the database.
#
# SECURITY: every statement below uses bind variables (:name). User input
# is never concatenated or string-formatted into SQL text, which protects
# against SQL injection and lets Oracle reuse cursors.
# =====================================================================
from __future__ import annotations

import datetime as dt
import os
import re
from dataclasses import dataclass
from typing import Any

import oracledb
import pandas as pd

# Oracle error codes for "table or view does not exist" / "object does not exist".
MISSING_OBJECT_CODES = {942, 4043}

# Application error codes raised by the PL/SQL package and the Phase VI trigger.
APP_ERRORS = {
    20101: "Double booking",
    20102: "Wake separation violation",
    20103: "Runway unusable",
    20104: "Not found",
    20105: "Invalid input",
    20106: "No free slot",
    20107: "No gate available",
    20200: "DML denied (weekday / public holiday rule)",
}


# ---------------------------------------------------------------------
# Connection settings
# ---------------------------------------------------------------------
@dataclass
class ConnSettings:
    user: str
    password: str | None
    dsn: str


def _secret(name: str) -> str | None:
    """Read a setting from the environment first, then st.secrets (if any)."""
    val = os.environ.get(name)
    if val:
        return val
    try:
        import streamlit as st  # imported lazily so db.py works without Streamlit

        if name in st.secrets:
            return str(st.secrets[name])
    except Exception:
        pass
    return None


def get_settings() -> ConnSettings:
    return ConnSettings(
        user=_secret("ORACLE_USER") or "ineza_admin",
        password=_secret("ORACLE_PASSWORD"),  # no default: never hard-code a password
        dsn=_secret("ORACLE_DSN") or "localhost:1521/ineza_28527_runway_db",
    )


def connect(settings: ConnSettings | None = None) -> oracledb.Connection:
    s = settings or get_settings()
    if not s.password:
        raise RuntimeError(
            "ORACLE_PASSWORD is not set. Export it as an environment variable "
            "or put it in innovation/.streamlit/secrets.toml (never commit it)."
        )
    # python-oracledb thin mode: no Oracle Client libraries needed.
    return oracledb.connect(user=s.user, password=s.password, dsn=s.dsn)


# ---------------------------------------------------------------------
# Error helpers
# ---------------------------------------------------------------------
class MissingObjectError(Exception):
    """Raised when a view/table/package has not been created yet."""


def ora_code(exc: BaseException) -> int | None:
    if isinstance(exc, oracledb.DatabaseError) and exc.args:
        err = exc.args[0]
        code = getattr(err, "code", None)
        if code:
            return int(code)
    m = re.search(r"ORA-(\d{5})", str(exc))
    return int(m.group(1)) if m else None


def ora_message(exc: BaseException) -> str:
    """Clean Oracle message: first ORA- line(s), without the PL/SQL stack lines."""
    if isinstance(exc, oracledb.DatabaseError) and exc.args:
        msg = getattr(exc.args[0], "message", str(exc))
    else:
        msg = str(exc)
    lines = [ln for ln in msg.splitlines() if ln.strip()]
    keep = [ln for ln in lines if not re.match(r"ORA-(06512|04088)", ln)]
    return "\n".join(keep or lines)


def describe_error(exc: BaseException) -> tuple[int | None, str]:
    code = ora_code(exc)
    label = APP_ERRORS.get(code or 0)
    msg = ora_message(exc)
    return code, (f"{label}: {msg}" if label else msg)


# ---------------------------------------------------------------------
# Read helpers (SELECT only, bind variables only)
# ---------------------------------------------------------------------
def query_df(conn: oracledb.Connection, sql: str, params: dict[str, Any] | None = None) -> pd.DataFrame:
    """Run a SELECT with bind variables and return a DataFrame.

    Raises MissingObjectError if a referenced object does not exist yet
    (ORA-00942 / ORA-04043), so the UI can show an info message instead of crashing.
    """
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [d[0].lower() for d in cur.description]
            rows = cur.fetchall()
        return pd.DataFrame(rows, columns=cols)
    except oracledb.DatabaseError as exc:
        if ora_code(exc) in MISSING_OBJECT_CODES:
            raise MissingObjectError(ora_message(exc)) from exc
        raise


def _day_bounds(day: dt.date) -> tuple[dt.datetime, dt.datetime]:
    start = dt.datetime.combine(day, dt.time.min)
    return start, start + dt.timedelta(days=1)


def get_session_info(conn) -> pd.DataFrame:
    return query_df(conn, "SELECT SYS_CONTEXT('USERENV','CON_NAME') AS con_name, USER AS db_user FROM dual")


def get_runways(conn) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT runway_id, runway_code, length_m, max_wake_category, runway_status
             FROM runways ORDER BY runway_code""",
    )


def get_users(conn) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT u.user_id, u.username, u.user_role, u.airline_id, a.carrier_code
             FROM system_users u
             LEFT JOIN airlines a ON a.airline_id = u.airline_id
            WHERE u.is_active = 'Y'
            ORDER BY u.user_role, u.username""",
    )


def get_slot_timeline(conn, day: dt.date, runway_codes: list[str] | None = None) -> pd.DataFrame:
    start, end = _day_bounds(day)
    df = query_df(
        conn,
        """SELECT slot_id, runway_code, slot_start, slot_end, flight, airline_name,
                  tail_number, aircraft_model, wake_category, destination,
                  sched_dep_time, slot_shift_min, override_flag, slot_status, request_id
             FROM vw_slot_timeline
            WHERE slot_start >= :d_start AND slot_start < :d_end
            ORDER BY runway_code, slot_start""",
        {"d_start": start, "d_end": end},
    )
    # Runway filter applied in pandas: keeps the SQL static and bind-only.
    if runway_codes:
        df = df[df["runway_code"].isin(runway_codes)]
    return df


def get_conflict_alerts(conn, day_from: dt.date, day_to: dt.date) -> pd.DataFrame:
    start, _ = _day_bounds(day_from)
    _, end = _day_bounds(day_to)
    return query_df(
        conn,
        """SELECT request_id, flight, requested_time, request_status, reject_reason, decided_at
             FROM vw_conflict_alerts
            WHERE requested_time >= :d_start AND requested_time < :d_end
            ORDER BY requested_time""",
        {"d_start": start, "d_end": end},
    )


def count_conflicts(conn, day: dt.date) -> int:
    start, end = _day_bounds(day)
    df = query_df(
        conn,
        """SELECT COUNT(*) AS n FROM vw_conflict_alerts
            WHERE requested_time >= :d_start AND requested_time < :d_end""",
        {"d_start": start, "d_end": end},
    )
    return int(df["n"].iloc[0]) if not df.empty else 0


def get_daily_runway_summary(conn, day_from: dt.date, day_to: dt.date) -> pd.DataFrame:
    start, _ = _day_bounds(day_from)
    _, end = _day_bounds(day_to)
    return query_df(
        conn,
        """SELECT slot_day, runway_code, slots, overrides, first_slot, last_slot
             FROM vw_daily_runway_summary
            WHERE slot_day >= :d_start AND slot_day < :d_end
            ORDER BY slot_day, runway_code""",
        {"d_start": start, "d_end": end},
    )


def get_daily_airline_summary(conn, day_from: dt.date, day_to: dt.date) -> pd.DataFrame:
    start, _ = _day_bounds(day_from)
    _, end = _day_bounds(day_to)
    return query_df(
        conn,
        """SELECT flight_day, carrier_code, airline_name, flights, cancelled,
                  avg_dep_delay_min, max_dep_delay_min
             FROM vw_daily_airline_summary
            WHERE flight_day >= :d_start AND flight_day < :d_end
            ORDER BY flight_day, flights DESC""",
        {"d_start": start, "d_end": end},
    )


def get_unslotted_flights(conn, day: dt.date, airline_id: int | None = None, limit: int = 300) -> pd.DataFrame:
    """Non-cancelled flights on a day that have no live request (PENDING/FLAGGED/
    APPROVED) and no ACTIVE runway slot, i.e. candidates for a new slot request."""
    start, end = _day_bounds(day)
    return query_df(
        conn,
        """SELECT fs.flight_id,
                  al.carrier_code || fs.flight_number AS flight,
                  al.airline_id, al.carrier_code,
                  fs.sched_dep_time, dst.faa_code AS destination,
                  fs.operation_type, fs.flight_status
             FROM flight_schedules fs
             JOIN airlines al  ON al.airline_id  = fs.airline_id
             JOIN airports dst ON dst.airport_id = fs.dest_airport_id
            WHERE fs.sched_dep_time >= :d_start AND fs.sched_dep_time < :d_end
              AND (:airline_id IS NULL OR fs.airline_id = :airline_id)
              AND fs.flight_status <> 'CANCELLED'
              AND NOT EXISTS (
                    SELECT 1 FROM slot_requests sr
                     WHERE sr.flight_id = fs.flight_id
                       AND sr.request_status IN ('PENDING','FLAGGED','APPROVED'))
              AND NOT EXISTS (
                    SELECT 1 FROM slot_requests sr
                      JOIN runway_slots rs ON rs.request_id = sr.request_id
                     WHERE sr.flight_id = fs.flight_id AND rs.slot_status = 'ACTIVE')
            ORDER BY fs.sched_dep_time
            FETCH FIRST :lim ROWS ONLY""",
        {"d_start": start, "d_end": end, "airline_id": airline_id, "lim": int(limit)},
    )


def get_requests(conn, day: dt.date, statuses: list[str]) -> pd.DataFrame:
    """Slot requests on a day with the given statuses (bound one by one)."""
    start, end = _day_bounds(day)
    allowed = {"PENDING", "FLAGGED", "APPROVED", "REJECTED", "CANCELLED"}
    statuses = [s for s in statuses if s in allowed] or ["PENDING"]
    # Only the placeholder NAMES (:s0, :s1, ...) are generated from a whitelist;
    # the status values themselves are passed as bind variables (no injection).
    ph = ", ".join(f":s{i}" for i in range(len(statuses)))
    params: dict[str, Any] = {f"s{i}": s for i, s in enumerate(statuses)}
    params.update({"d_start": start, "d_end": end})
    return query_df(
        conn,
        f"""SELECT sr.request_id, al.carrier_code || fs.flight_number AS flight,
                   sr.flight_id, sr.requested_time, sr.request_status, sr.reject_reason,
                   rw.runway_code, rs.slot_id, rs.slot_start, rs.override_flag
              FROM slot_requests sr
              JOIN flight_schedules fs ON fs.flight_id = sr.flight_id
              JOIN airlines al ON al.airline_id = fs.airline_id
              LEFT JOIN runway_slots rs ON rs.request_id = sr.request_id AND rs.slot_status = 'ACTIVE'
              LEFT JOIN runways rw ON rw.runway_id = rs.runway_id
             WHERE sr.requested_time >= :d_start AND sr.requested_time < :d_end
               AND sr.request_status IN ({ph})
             ORDER BY sr.requested_time""",
        params,
    )


def get_request(conn, request_id: int) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT sr.request_id, sr.request_status, sr.reject_reason, sr.requested_time,
                  rs.slot_id, rw.runway_code, rs.slot_start, rs.slot_end, rs.override_flag
             FROM slot_requests sr
             LEFT JOIN runway_slots rs ON rs.request_id = sr.request_id AND rs.slot_status = 'ACTIVE'
             LEFT JOIN runways rw ON rw.runway_id = rs.runway_id
            WHERE sr.request_id = :rid""",
        {"rid": int(request_id)},
    )


def get_slot_audit(conn, limit: int = 200) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT audit_id, event_type, request_id, slot_id, flight_id, runway_id,
                  performed_by, event_time, details
             FROM slot_audit_logs
            ORDER BY event_time DESC, audit_id DESC
            FETCH FIRST :lim ROWS ONLY""",
        {"lim": int(limit)},
    )


def get_dml_audit(conn, limit: int = 500) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT audit_id, db_user, action_time, table_name, operation, result, message
             FROM dml_audit_log
            ORDER BY action_time DESC, audit_id DESC
            FETCH FIRST :lim ROWS ONLY""",
        {"lim": int(limit)},
    )


def get_dml_audit_summary(conn) -> pd.DataFrame:
    return query_df(
        conn,
        """SELECT TRUNC(action_time) AS action_day, db_user, result, COUNT(*) AS n
             FROM dml_audit_log
            GROUP BY TRUNC(action_time), db_user, result
            ORDER BY action_day, db_user, result""",
    )


def get_holidays(conn) -> pd.DataFrame:
    return query_df(conn, "SELECT holiday_date, holiday_name FROM holidays ORDER BY holiday_date")


# ---------------------------------------------------------------------
# Write path: PL/SQL procedures only. Procedures do NOT commit, so we
# commit on success and roll back on any error (including ORA-20200).
# ---------------------------------------------------------------------
def submit_request(conn, flight_id: int, requested_by: int, requested_time: dt.datetime,
                   runway_id: int | None = None, commit: bool = True) -> int:
    try:
        with conn.cursor() as cur:
            out_id = cur.var(oracledb.DB_TYPE_NUMBER)
            cur.callproc(
                "pkg_runway_mgmt.submit_request",
                [int(flight_id), int(requested_by), requested_time,
                 None if runway_id is None else int(runway_id), out_id],
            )
        if commit:
            conn.commit()
        return int(out_id.getvalue())
    except Exception:
        conn.rollback()
        raise


def assign_slot(conn, request_id: int, approved_by: int | None = None, override: bool = False,
                max_shift_min: int = 15, commit: bool = True) -> tuple[int | None, str]:
    try:
        with conn.cursor() as cur:
            out_slot = cur.var(oracledb.DB_TYPE_NUMBER)
            out_result = cur.var(oracledb.DB_TYPE_VARCHAR, 30)
            cur.callproc(
                "pkg_runway_mgmt.assign_slot",
                [int(request_id), None if approved_by is None else int(approved_by),
                 "Y" if override else "N", int(max_shift_min), out_slot, out_result],
            )
        if commit:
            conn.commit()
        slot = out_slot.getvalue()
        return (int(slot) if slot is not None else None), (out_result.getvalue() or "")
    except Exception:
        conn.rollback()
        raise


def submit_and_allocate(conn, flight_id: int, requested_by: int, requested_time: dt.datetime,
                        runway_id: int | None = None) -> tuple[int, int | None, str]:
    """submit_request + assign_slot in ONE transaction (commit once at the end)."""
    try:
        rid = submit_request(conn, flight_id, requested_by, requested_time, runway_id, commit=False)
        slot_id, result = assign_slot(conn, rid, approved_by=None, commit=False)
        conn.commit()
        return rid, slot_id, result
    except Exception:
        conn.rollback()
        raise


def cancel_slot(conn, request_id: int, reason: str, commit: bool = True) -> None:
    try:
        with conn.cursor() as cur:
            cur.callproc("pkg_runway_mgmt.cancel_slot", [int(request_id), reason])
        if commit:
            conn.commit()
    except Exception:
        conn.rollback()
        raise


def assign_gate(conn, flight_id: int, assigned_by: int, gate_id: int | None = None) -> int | None:
    try:
        with conn.cursor() as cur:
            gate = cur.var(oracledb.DB_TYPE_NUMBER)
            gate.setvalue(0, None if gate_id is None else int(gate_id))
            cur.callproc("pkg_runway_mgmt.assign_gate", [int(flight_id), int(assigned_by), gate])
        conn.commit()
        val = gate.getvalue()
        return int(val) if val is not None else None
    except Exception:
        conn.rollback()
        raise
