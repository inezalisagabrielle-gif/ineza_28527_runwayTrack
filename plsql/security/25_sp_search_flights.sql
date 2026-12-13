-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/security/25_sp_search_flights.sql
-- Purpose : Phase VI SQL-injection protection: flight search with dynamic SQL done safely (bind variables + DBMS_ASSERT).
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_search_flights (
  p_carrier_code IN VARCHAR2,
  p_sort_column  IN VARCHAR2 DEFAULT 'SCHED_DEP_TIME'
) RETURN SYS_REFCURSOR
IS
  v_cur  SYS_REFCURSOR;
  v_sort VARCHAR2(30);
BEGIN
  -- 1) identifiers cannot be bound: allow-list + DBMS_ASSERT
  IF UPPER(p_sort_column) NOT IN ('SCHED_DEP_TIME', 'FLIGHT_NUMBER', 'DISTANCE_MI') THEN
    RAISE_APPLICATION_ERROR(-20105, 'Sort column not allowed: ' || p_sort_column);
  END IF;
  v_sort := DBMS_ASSERT.SIMPLE_SQL_NAME(UPPER(p_sort_column));

  -- 2) values are ALWAYS bind variables (:carrier) - user text never becomes SQL code
  OPEN v_cur FOR
    'SELECT fs.flight_id, al.carrier_code, fs.flight_number, fs.sched_dep_time, fs.flight_status
       FROM flight_schedules fs JOIN airlines al ON al.airline_id = fs.airline_id
      WHERE al.carrier_code = :carrier
      ORDER BY fs.' || v_sort
    USING p_carrier_code;
  RETURN v_cur;
END fn_search_flights;
/
SHOW ERRORS
GRANT EXECUTE ON fn_search_flights TO runway_atc_role;
