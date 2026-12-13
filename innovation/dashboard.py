# =====================================================================
# Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
# Project : Kigali Smart Airport - Runway Slot Scheduling and
#           Conflict Prevention System
# File    : innovation/dashboard.py
# Purpose : Live dashboard page. Runs fixed SELECT statements only and
#           re-reads the PDB every 30 seconds.
# =====================================================================
from __future__ import annotations

import datetime as dt

import altair as alt
import pandas as pd
import streamlit as st

import db

MUTED, BLUE, RED = "#9aa5ab", "#1f6fb2", "#b3261e"
OUTCOMES = ["On time", "Late", "Cancelled"]
WAKE = {"H": "Heavy", "M": "Medium", "L": "Light"}

SQL = {
    "flights": """
        SELECT fs.sched_dep_time, al.airline_name AS airline,
               NVL(aty.wake_category, 'M') AS wake, fs.flight_status,
               ROUND((fs.actual_dep_time - fs.sched_dep_time) * 1440) AS delay_min
          FROM flight_schedules fs
          JOIN airlines al ON al.airline_id = fs.airline_id
          LEFT JOIN aircraft ac ON ac.aircraft_id = fs.aircraft_id
          LEFT JOIN aircraft_types aty ON aty.aircraft_type_id = ac.aircraft_type_id""",
    "slots": """
        SELECT runway_code, slot_start, slot_end, flight, airline_name AS airline,
               wake_category AS wake, destination, slot_shift_min, override_flag
          FROM vw_slot_timeline WHERE slot_status = 'ACTIVE'""",
    "requests": """
        SELECT sr.request_status, sr.requested_time, al.airline_name AS airline,
               al.carrier_code || fs.flight_number AS flight, sr.reject_reason
          FROM slot_requests sr
          JOIN flight_schedules fs ON fs.flight_id = sr.flight_id
          JOIN airlines al ON al.airline_id = fs.airline_id""",
    "runways": "SELECT runway_code, length_m, max_wake_category, runway_status FROM runways ORDER BY runway_code",
    "audit_totals": "SELECT result, COUNT(*) AS attempts FROM dml_audit_log GROUP BY result",
    "audit": """
        SELECT action_time, db_user, table_name, operation, result, message
          FROM dml_audit_log ORDER BY action_time DESC, audit_id DESC FETCH FIRST 50 ROWS ONLY""",
}


def read(conn, name: str) -> pd.DataFrame | None:
    """Rows of one query, or None when its table or view is not there yet."""
    try:
        return db.query_df(conn, SQL[name])
    except db.MissingObjectError:
        return None


def missing(what: str, script: str) -> None:
    st.info(f"{what} not found in this PDB for this user. Run `{script}` as ineza_admin first.")


def share(part: int, whole: int) -> str:
    return f"{100 * part / whole:.1f}%" if whole else "–"


@st.fragment(run_every="30s")
def page_dashboard(get_conn) -> None:
    st.header("Live dashboard")
    try:
        conn = get_conn()
        data = {name: read(conn, name) for name in SQL}
    except Exception as exc:  # noqa: BLE001
        st.error(f"Could not read from Oracle: {db.describe_error(exc)[1]}")
        return
    st.caption(f"Read from the PDB at {dt.datetime.now():%H:%M:%S}. Refreshes every 30 seconds.")

    flights = data["flights"]
    if flights is None:
        missing("Flight tables", "run_all.sql")
        return
    if flights.empty:
        st.info("The flight tables exist but are empty. Run `database/dml/07_load_tables.sql` first.")
        return

    flights["delay_min"] = pd.to_numeric(flights["delay_min"])
    flights["day"] = flights["sched_dep_time"].dt.date
    flights["hour"] = flights["sched_dep_time"].dt.hour
    flights["outcome"] = "On time"
    flights.loc[flights["delay_min"] > 15, "outcome"] = "Late"
    flights.loc[flights["flight_status"] == "CANCELLED", "outcome"] = "Cancelled"

    left, right = st.columns(2)
    day = left.selectbox("Day", [None, *sorted(flights["day"].unique())],
                         format_func=lambda d: "All days" if d is None else f"{d:%a} {d.day} {d:%b %Y}", key="day")
    airline = right.selectbox("Airline", [None, *sorted(flights["airline"].unique())],
                              format_func=lambda a: a or "All airlines", key="airline")

    def pick(df, time_col):
        if day is not None:
            df = df[df[time_col].dt.date == day]
        return df if airline is None else df[df["airline"] == airline]

    f = pick(flights, "sched_dep_time")
    slots = None if data["slots"] is None else pick(data["slots"], "slot_start").copy()
    requests = None if data["requests"] is None else pick(data["requests"], "requested_time")
    counts = f["outcome"].value_counts()
    departed = len(f) - counts.get("Cancelled", 0)

    k = st.columns(6)
    k[0].metric("Scheduled flights", f"{len(f):,}")
    k[1].metric("Left over 15 min late", share(counts.get("Late", 0), departed))
    k[2].metric("Cancelled", int(counts.get("Cancelled", 0)))
    k[3].metric("Active runway slots", "–" if slots is None else f"{len(slots):,}")
    k[4].metric("Flagged or rejected", "–" if requests is None else int(requests["request_status"].isin(["FLAGGED", "REJECTED"]).sum()))
    totals = data["audit_totals"]
    k[5].metric("Changes denied, all time", "–" if totals is None else int(totals.loc[totals["result"] == "DENIED", "attempts"].sum()))

    st.subheader("Departures by scheduled hour")
    by_hour = f.groupby(["hour", "outcome"]).size().reset_index(name="flights")
    by_hour["rank"] = by_hour["outcome"].map(OUTCOMES.index)
    st.altair_chart(alt.Chart(by_hour).mark_bar(cornerRadius=2).encode(
        x=alt.X("hour:O", title="Scheduled hour", axis=alt.Axis(labelAngle=0)),
        y=alt.Y("flights:Q", title="Flights"),
        color=alt.Color("outcome:N", title=None, sort=OUTCOMES, legend=alt.Legend(orient="top"),
                        scale=alt.Scale(domain=OUTCOMES, range=[MUTED, BLUE, RED])),
        order="rank:Q", tooltip=["hour", "outcome", "flights"]).properties(height=300), width="stretch")

    st.subheader("Runway slots")
    if slots is None:
        missing("Slot timeline", "run_all.sql")
    elif slots.empty:
        st.info("No active slots for this selection. 7 July has none until you request them. "
                "If every day is empty, run `plsql/run_batch_allocation.sql`.")
    elif day is None:
        slots["day"] = slots["slot_start"].dt.strftime("%Y-%m-%d")
        per = slots.groupby(["day", "runway_code"]).size().reset_index(name="slots")
        st.altair_chart(alt.Chart(per).mark_bar(cornerRadius=2, color=BLUE).encode(
            x=alt.X("day:O", title=None, axis=alt.Axis(labelAngle=-40)), y=alt.Y("slots:Q", title="Slots"),
            column=alt.Column("runway_code:N", title="Active slots per day on each runway"),
            tooltip=["runway_code", "day", "slots"]).properties(height=220, width=240))
        st.caption("Choose a day above to see its runway timeline.")
    else:
        slots["wake"] = slots["wake"].map(WAKE)
        st.altair_chart(alt.Chart(slots).mark_bar(height=22).encode(
            x=alt.X("slot_start:T", title="Time, scroll to zoom", axis=alt.Axis(format="%H:%M")), x2="slot_end:T",
            y=alt.Y("runway_code:N", title="Runway"),
            color=alt.Color("wake:N", title="Wake category", legend=alt.Legend(orient="top"),
                            scale=alt.Scale(domain=list(WAKE.values()), range=[RED, BLUE, "#c98a00"])),
            tooltip=["flight", "airline", "destination", "wake", alt.Tooltip("slot_start:T", format="%H:%M"),
                     alt.Tooltip("slot_shift_min:Q", title="moved by (min)"), "override_flag"],
        ).properties(height=220).interactive(bind_y=False), width="stretch")

    a, b = st.columns(2)
    with a:
        st.subheader("Airlines")
        table = f.groupby("airline").agg(Flights=("airline", "size"), Late=("outcome", lambda s: (s == "Late").sum()),
                                         Cancelled=("outcome", lambda s: (s == "Cancelled").sum()),
                                         delay=("delay_min", "mean")).reset_index()
        table["Late %"] = (100 * table["Late"] / (table["Flights"] - table["Cancelled"]).replace(0, pd.NA)).astype("Float64").round(1)
        table["Average delay, min"] = table.pop("delay").round(1)
        st.dataframe(table.rename(columns={"airline": "Airline"}).sort_values("Flights", ascending=False),
                     hide_index=True, width="stretch")
    with b:
        st.subheader("Runways")
        if data["runways"] is not None:
            st.dataframe(data["runways"].rename(columns={"runway_code": "Runway", "length_m": "Length, m",
                         "max_wake_category": "Largest wake category", "runway_status": "Status"}),
                         hide_index=True, width="stretch")

    st.subheader("Latest audited changes")
    if data["audit"] is None:
        missing("Audit log", "plsql/run_phase6.sql")
    elif data["audit"].empty:
        st.info("No change attempts have been logged yet.")
    else:
        st.dataframe(data["audit"], hide_index=True, width="stretch")
