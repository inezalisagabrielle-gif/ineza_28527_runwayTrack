-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : trace/run_trace.sql
-- Purpose : Phase VI: trace two transactions with SQL Trace for TKPROF - (A) row-by-row updates in a loop, (B) one set-based update. Both are rolled back.
-- =====================================================================
-- Run as ineza_admin on a WEEKEND (or the guard triggers deny the DML), or
-- first: EXEC pkg_dml_guard.set_test_date(NEXT_DAY(SYSDATE, 'SATURDAY'))
SET SERVEROUTPUT ON
COLUMN trace_file FORMAT A100
EXEC pkg_dml_guard.set_test_date(NEXT_DAY(TRUNC(SYSDATE), 'SATURDAY'))

-- ---------- Transaction A: slow-by-slow (one UPDATE per row) ----------
ALTER SESSION SET tracefile_identifier = 'runway_txn_a';
ALTER SESSION SET timed_statistics = TRUE;
ALTER SESSION SET statistics_level = ALL;
EXEC DBMS_SESSION.SET_SQL_TRACE(TRUE)
BEGIN
  FOR r IN (SELECT flight_id FROM flight_schedules WHERE TRUNC(sched_dep_time) = DATE '2013-07-02') LOOP
    UPDATE flight_schedules SET flight_status = flight_status WHERE flight_id = r.flight_id;
  END LOOP;
END;
/
ROLLBACK;
EXEC DBMS_SESSION.SET_SQL_TRACE(FALSE)
SELECT value trace_file FROM v$diag_info WHERE name = 'Default Trace File';

-- ---------- Transaction B: one set-based UPDATE -----------------------
ALTER SESSION SET tracefile_identifier = 'runway_txn_b';
EXEC DBMS_SESSION.SET_SQL_TRACE(TRUE)
UPDATE flight_schedules SET flight_status = flight_status
 WHERE TRUNC(sched_dep_time) = DATE '2013-07-02';
ROLLBACK;
EXEC DBMS_SESSION.SET_SQL_TRACE(FALSE)
SELECT value trace_file FROM v$diag_info WHERE name = 'Default Trace File';
EXEC pkg_dml_guard.clear_test_date
-- Next: format both files with TKPROF (see trace/README.md).
