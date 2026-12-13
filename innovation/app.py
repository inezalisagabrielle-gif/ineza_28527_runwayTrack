# =====================================================================
# Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
# Project : Kigali Smart Airport - Runway Slot Scheduling and
#           Conflict Prevention System
# File    : innovation/app.py
# Purpose : Innovation UI (Streamlit). Reads views, calls PL/SQL procedures.
#           Business rules live in PL/SQL; this app never writes tables.
# Run     : streamlit run app.py
# =====================================================================
from __future__ import annotations

import datetime as dt

import altair as alt
import pandas as pd
import streamlit as st

import dashboard
import db

st.set_page_config(page_title="Kigali Smart Airport - Runway Slots", page_icon=":airplane:", layout="wide")

DATA_FIRST = dt.date(2013, 7, 1)  # historical dataset: JFK, 1-7 July 2013
DATA_LAST = dt.date(2013, 7, 7)
WAKE_COLORS = alt.Scale(domain=["H", "M", "L"], range=["#c0392b", "#2e86c1", "#27ae60"])


# ---------------------------------------------------------------------
# Connection (one per browser session; reconnect if it dropped)
# ---------------------------------------------------------------------
def get_conn():
    conn = st.session_state.get("conn")
    if conn is not None:
        try:
            conn.ping()
            return conn
        except Exception:
            st.session_state.pop("conn", None)
    conn = db.connect()
    st.session_state["conn"] = conn
    return conn


def sign_in() -> None:
    """Ask for the Oracle password when none is configured. It is never saved."""
    s = db.get_settings()
    with st.form("sign_in", width=460):
        st.subheader("Sign in to Oracle")
        user = st.text_input("User", s.user)
        password = st.text_input("Password", type="password")
        dsn = st.text_input("PDB address", s.dsn)
        if st.form_submit_button("Connect", type="primary"):
            if not password:
                st.warning("Type your Oracle password first.")
            else:
                try:
                    st.session_state["conn"] = db.connect(db.ConnSettings(user, password, dsn))
                    st.rerun()
                except db.oracledb.Error as exc:
                    st.error(f"Could not connect. {db.describe_error(exc)[1]}")
    st.caption("The password is used only to connect. It is not saved.")


def safe_read(fn, *args, missing_msg: str | None = None, **kwargs) -> pd.DataFrame | None:
    """Run a read helper; show a friendly message when the object is missing."""
    try:
        return fn(get_conn(), *args, **kwargs)
    except db.MissingObjectError as exc:
        st.info(missing_msg or f"Object not created yet - {exc}")
    except Exception as exc:  # noqa: BLE001
        st.error(db.describe_error(exc)[1])
    return None


def show_db_error(exc: Exception) -> None:
    code, msg = db.describe_error(exc)
    if code == 20200:
        st.error(f"DENIED by database rule (ORA-20200)\n\n{msg}\n\n"
                 "Changes are only allowed on weekends that are not public holidays. "
                 "The transaction was rolled back and the attempt was audited.")
    else:
        st.error(f"Oracle error{f' ORA-{code}' if code else ''}\n\n{msg}")


def day_picker(label: str, key: str) -> dt.date:
    return st.date_input(label, value=DATA_FIRST, min_value=DATA_FIRST - dt.timedelta(days=30),
                         max_value=DATA_LAST + dt.timedelta(days=30), key=key)


def range_picker(key: str) -> tuple[dt.date, dt.date]:
    val = st.date_input("Date range", value=(DATA_FIRST, DATA_LAST), key=key)
    if isinstance(val, (tuple, list)) and len(val) == 2:
        return val[0], val[1]
    d = val[0] if isinstance(val, (tuple, list)) else val
    return d, d


# ---------------------------------------------------------------------
# Header
# ---------------------------------------------------------------------
st.title("Kigali Smart Airport")
st.caption("Runway Slot Scheduling and Conflict Prevention System - INEZA Lisa Gabrielle (28527), INSY 8311 AUCA")

if "conn" not in st.session_state and not db.get_settings().password:
    sign_in()
    st.stop()

try:
    info = db.get_session_info(get_conn())
    st.success(f"Connected to PDB **{info['con_name'].iloc[0]}** as **{info['db_user'].iloc[0]}**", icon=":material/database:")
except Exception as exc:  # noqa: BLE001
    st.error(f"Cannot connect to Oracle: {db.describe_error(exc)[1]}")
    s = db.get_settings()
    st.info(f"User: `{s.user}` - DSN: `{s.dsn}` - set ORACLE_USER / ORACLE_PASSWORD / ORACLE_DSN "
            "as environment variables or in .streamlit/secrets.toml.")
    if st.button("Sign in again"):
        st.session_state.pop("conn", None)
        st.rerun()
    st.stop()

page = st.sidebar.radio(
    "Navigation",
    ["Live dashboard", "Runway timeline", "Slot request", "Conflict alerts", "Audit & security"],
)
st.sidebar.markdown("---")
st.sidebar.caption("All writes go through `pkg_runway_mgmt` procedures. "
                   "All SQL uses bind variables.")


# ---------------------------------------------------------------------
# Page 1: Runway timeline
# ---------------------------------------------------------------------
def page_timeline() -> None:
    st.header("Runway timeline")
    runways = safe_read(db.get_runways)
    codes = runways["runway_code"].tolist() if runways is not None else []
    c1, c2 = st.columns([1, 3])
    with c1:
        day = day_picker("Day", "tl_day")
    with c2:
        chosen = st.multiselect("Runways", codes, default=codes, key="tl_rw")

    df = safe_read(db.get_slot_timeline, day, chosen)
    if df is None:
        return
    conflicts = safe_read(db.count_conflicts, day)

    k1, k2, k3, k4 = st.columns(4)
    k1.metric("Slots", len(df))
    k2.metric("Overrides", int((df["override_flag"] == "Y").sum()) if not df.empty else 0)
    k3.metric("Conflicts (flagged / rejected)", "-" if conflicts is None else int(conflicts))
    k4.metric("Avg shift (min)", f"{df['slot_shift_min'].astype(float).mean():.1f}" if not df.empty else "-")

    if df.empty:
        st.info("No slots for this day / runway selection.")
        return

    chart = (
        alt.Chart(df)
        .mark_bar(height=14, cornerRadius=2)
        .encode(
            x=alt.X("slot_start:T", title="Time", axis=alt.Axis(format="%H:%M")),
            x2="slot_end:T",
            y=alt.Y("runway_code:N", title="Runway"),
            color=alt.Color("wake_category:N", title="Wake", scale=WAKE_COLORS),
            stroke=alt.condition("datum.override_flag == 'Y'", alt.value("black"), alt.value(None)),
            tooltip=["flight", "airline_name", "aircraft_model", "wake_category", "destination",
                     alt.Tooltip("slot_start:T", format="%H:%M"), alt.Tooltip("slot_end:T", format="%H:%M"),
                     "slot_shift_min", "override_flag", "slot_status"],
        )
        .properties(height=max(160, 60 * df["runway_code"].nunique()))
        .interactive(bind_y=False)
    )
    st.altair_chart(chart, width="stretch")
    st.caption("Bars coloured by wake category (H / M / L); black outline = ATC override. Scroll to zoom.")
    st.dataframe(df, width="stretch", hide_index=True)

    with st.expander("Daily runway summary (vw_daily_runway_summary, 1-7 July)"):
        summ = safe_read(db.get_daily_runway_summary, DATA_FIRST, DATA_LAST)
        if summ is not None and not summ.empty:
            st.altair_chart(
                alt.Chart(summ).mark_bar().encode(
                    x=alt.X("yearmonthdate(slot_day):O", title="Day"),
                    y=alt.Y("slots:Q", title="Slots"),
                    color=alt.Color("runway_code:N", title="Runway"),
                    tooltip=["runway_code", "slots", "overrides"],
                ),
                width="stretch",
            )
            st.dataframe(summ, width="stretch", hide_index=True)


# ---------------------------------------------------------------------
# Page 2: Slot request
# ---------------------------------------------------------------------
def page_request() -> None:
    st.header("Slot request")
    users = safe_read(db.get_users)
    if users is None or users.empty:
        st.warning("No system users found.")
        return
    users["label"] = users.apply(
        lambda r: f"{r.username} ({r.user_role}{' - ' + str(r.carrier_code) if pd.notna(r.carrier_code) else ''})",
        axis=1)
    label = st.selectbox("Acting user", users["label"].tolist(), key="rq_user")
    user = users[users["label"] == label].iloc[0]
    is_atc = user["user_role"] in ("ATC", "MANAGER")
    airline_id = int(user["airline_id"]) if pd.notna(user["airline_id"]) else None

    tab_new, tab_manage = st.tabs(["New request", "Manage requests"])
    with tab_new:
        new_request_tab(user, airline_id)
    with tab_manage:
        manage_requests_tab(user, is_atc, airline_id)


def new_request_tab(user: pd.Series, airline_id: int | None) -> None:
    c1, c2 = st.columns(2)
    with c1:
        day = day_picker("Flight day", "rq_day")
    flights = safe_read(db.get_unslotted_flights, day, airline_id)
    if flights is None:
        return
    if flights.empty:
        st.info("No flights without an active slot on this day"
                + (" for your airline." if airline_id else ".")
                + " Tip: cancel a slot under 'Manage requests' to free a flight, then request it again.")
        return
    flights["label"] = flights.apply(
        lambda r: f"{r.flight} -> {r.destination}  (sched {r.sched_dep_time:%H:%M}, id {r.flight_id})", axis=1)
    with c2:
        flabel = st.selectbox(f"Flight without an active slot ({len(flights)})", flights["label"].tolist(),
                              key="rq_flight")
    flight = flights[flights["label"] == flabel].iloc[0]
    runways = safe_read(db.get_runways)
    rw_opts = ["(let the system choose)"] + (runways["runway_code"].tolist() if runways is not None else [])

    c3, c4 = st.columns(2)
    with c3:
        req_time = st.time_input("Requested time", value=flight["sched_dep_time"].time(),
                                 step=dt.timedelta(minutes=1), key=f"rq_time_{flight.flight_id}")
    with c4:
        rw_choice = st.selectbox("Preferred runway", rw_opts, key="rq_rw")
    runway_id = None
    if runways is not None and rw_choice in runways["runway_code"].values:
        runway_id = int(runways.loc[runways["runway_code"] == rw_choice, "runway_id"].iloc[0])

    if st.button("Submit & allocate", type="primary"):
        requested = dt.datetime.combine(flight["sched_dep_time"].date(), req_time)
        try:
            rid, slot_id, result = db.submit_and_allocate(
                get_conn(), int(flight["flight_id"]), int(user["user_id"]), requested, runway_id)
            st.session_state["last_request_id"] = rid
            show_result(rid, slot_id, result)
        except Exception as exc:  # noqa: BLE001
            show_db_error(exc)


def manage_requests_tab(user: pd.Series, is_atc: bool, airline_id: int | None) -> None:
    day_m = day_picker("Request day", "mg_day")
    reqs = safe_read(db.get_requests, day_m, ["PENDING", "FLAGGED", "APPROVED"])
    if reqs is None:
        return
    if airline_id is not None:
        st.caption("Airline officers see all live requests; the database decides what they may change.")
    st.dataframe(reqs, width="stretch", hide_index=True)
    if reqs.empty:
        st.info("No live requests on this day.")
        return
    ids = reqs["request_id"].astype(int).tolist()
    last = st.session_state.get("last_request_id")
    rid = st.selectbox("Request", ids, index=ids.index(last) if last in ids else 0, key="mg_req",
                       format_func=lambda i: f"#{i} - {reqs.loc[reqs.request_id == i, 'flight'].iloc[0]} "
                                             f"({reqs.loc[reqs.request_id == i, 'request_status'].iloc[0]})")
    status = reqs.loc[reqs["request_id"] == rid, "request_status"].iloc[0]

    if status in ("FLAGGED", "PENDING"):
        st.subheader("Re-run allocation (ATC)")
        if not is_atc:
            st.info("Only ATC / manager users can override or widen the search window.")
        else:
            c1, c2 = st.columns(2)
            override = c1.checkbox("Override (approve FLAGGED as-is)", key="mg_ovr")
            max_shift = c2.select_slider("Max shift (minutes)", options=[15, 30, 60, 120], value=120, key="mg_shift")
            if st.button("Re-run assign_slot"):
                try:
                    slot_id, result = db.assign_slot(get_conn(), int(rid), int(user["user_id"]),
                                                     override, int(max_shift))
                    show_result(int(rid), slot_id, result)
                except Exception as exc:  # noqa: BLE001
                    show_db_error(exc)

    st.subheader("Cancel")
    reason = st.text_input("Reason", value="Cancelled from Streamlit UI", max_chars=200, key="mg_reason")
    if st.button("Cancel slot / request"):
        try:
            db.cancel_slot(get_conn(), int(rid), reason)
            st.success(f"Request #{rid} cancelled.")
        except Exception as exc:  # noqa: BLE001
            show_db_error(exc)


def show_result(rid: int, slot_id: int | None, result: str) -> None:
    msg = f"Request #{rid}: **{result}**" + (f" - slot #{slot_id}" if slot_id else "")
    {"APPROVED": st.success, "FLAGGED": st.warning}.get(result, st.error)(msg)
    detail = safe_read(db.get_request, rid)
    if detail is not None:
        st.dataframe(detail, width="stretch", hide_index=True)


# ---------------------------------------------------------------------
# Page 3: Conflict alerts
# ---------------------------------------------------------------------
def page_conflicts() -> None:
    st.header("Conflict alerts")
    c1, c2, c3 = st.columns([2, 1, 2])
    with c1:
        d1, d2 = range_picker("cf_range")
    with c2:
        statuses = st.multiselect("Status", ["FLAGGED", "REJECTED"], default=["FLAGGED", "REJECTED"], key="cf_st")
    with c3:
        text = st.text_input("Flight / reason contains", key="cf_txt")
    df = safe_read(db.get_conflict_alerts, d1, d2)
    if df is None:
        return
    # Filtering in pandas (no SQL built from user text).
    df = df[df["request_status"].isin(statuses)]
    if text:
        mask = (df["flight"].str.contains(text, case=False, regex=False, na=False)
                | df["reject_reason"].fillna("").str.contains(text, case=False, regex=False))
        df = df[mask]
    k1, k2 = st.columns(2)
    k1.metric("Flagged", int((df["request_status"] == "FLAGGED").sum()))
    k2.metric("Rejected", int((df["request_status"] == "REJECTED").sum()))
    if df.empty:
        st.info("No conflict alerts for this filter.")
    else:
        st.dataframe(df, width="stretch", hide_index=True)


# ---------------------------------------------------------------------
# Page 4: Audit & security
# ---------------------------------------------------------------------
def page_audit() -> None:
    st.header("Audit & security")

    st.subheader("Slot audit log (latest 200)")
    sa = safe_read(db.get_slot_audit, 200)
    if sa is not None:
        if sa.empty:
            st.info("No slot audit events yet.")
        else:
            st.dataframe(sa, width="stretch", hide_index=True)

    st.subheader("DML audit (Phase VI weekday / holiday rule)")
    msg = "dml_audit_log not created yet (Phase VI). It will appear here once the trigger scripts are run."
    summ = safe_read(db.get_dml_audit_summary, missing_msg=msg)
    if summ is not None:
        if summ.empty:
            st.info("No DML attempts audited yet.")
        else:
            k1, k2 = st.columns(2)
            k1.metric("Allowed", int(summ.loc[summ["result"] == "ALLOWED", "n"].sum()))
            k2.metric("Denied", int(summ.loc[summ["result"] == "DENIED", "n"].sum()))
            st.altair_chart(
                alt.Chart(summ).mark_bar().encode(
                    x=alt.X("yearmonthdate(action_day):O", title="Day"),
                    xOffset="result:N",
                    y=alt.Y("n:Q", title="Attempts"),
                    color=alt.Color("result:N", scale=alt.Scale(domain=["ALLOWED", "DENIED"],
                                                                range=["#27ae60", "#c0392b"])),
                    tooltip=["db_user", "result", "n"],
                    column=alt.Column("db_user:N", title="DB user"),
                ),
            )
            log = safe_read(db.get_dml_audit, 500, missing_msg=msg)
            if log is not None:
                st.dataframe(log, width="stretch", hide_index=True)

    st.subheader("Public holidays")
    hol = safe_read(db.get_holidays, missing_msg="holidays table not created yet (Phase VI).")
    if hol is not None:
        st.dataframe(hol, width="stretch", hide_index=True)


{"Live dashboard": lambda: dashboard.page_dashboard(get_conn), "Runway timeline": page_timeline, "Slot request": page_request,
 "Conflict alerts": page_conflicts, "Audit & security": page_audit}[page]()
