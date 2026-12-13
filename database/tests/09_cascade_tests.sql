-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/tests/09_cascade_tests.sql
-- Purpose : Phase IV Task 4: demonstrate ON DELETE CASCADE, ON DELETE SET NULL and NO ACTION. Everything is rolled back at the end.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SPOOL tests/results/09_cascade_tests.txt
DECLARE
  v_flight_id   flight_schedules.flight_id%TYPE;
  v_aircraft_id aircraft.aircraft_id%TYPE;
  v_user_id     system_users.user_id%TYPE;
  v_before      NUMBER;
  v_after       NUMBER;
  e_child_found EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_child_found, -2292);
BEGIN
  SAVEPOINT cascade_demo;

  -- 1) ON DELETE CASCADE: flight -> slot_requests (-> runway_slots)
  SELECT MIN(flight_id) INTO v_flight_id FROM slot_requests;
  SELECT COUNT(*) INTO v_before FROM slot_requests WHERE flight_id = v_flight_id;
  DELETE FROM flight_schedules WHERE flight_id = v_flight_id;
  SELECT COUNT(*) INTO v_after FROM slot_requests WHERE flight_id = v_flight_id;
  DBMS_OUTPUT.PUT_LINE('CASCADE  : flight ' || v_flight_id || ' deleted; its slot requests '
                       || v_before || ' -> ' || v_after || '  (children deleted)');

  -- 2) ON DELETE SET NULL: aircraft -> flight_schedules.aircraft_id
  SELECT aircraft_id INTO v_aircraft_id FROM (
    SELECT aircraft_id FROM flight_schedules WHERE aircraft_id IS NOT NULL
     GROUP BY aircraft_id ORDER BY COUNT(*) DESC) WHERE ROWNUM = 1;
  SELECT COUNT(*) INTO v_before FROM flight_schedules WHERE aircraft_id = v_aircraft_id;
  DELETE FROM aircraft WHERE aircraft_id = v_aircraft_id;
  SELECT COUNT(*) INTO v_after FROM flight_schedules WHERE aircraft_id = v_aircraft_id;
  DBMS_OUTPUT.PUT_LINE('SET NULL : aircraft ' || v_aircraft_id || ' deleted; flights pointing to it '
                       || v_before || ' -> ' || v_after || '  (flights kept, aircraft_id now NULL)');

  -- 3) ON DELETE SET NULL: system_users -> slot_requests.requested_by
  SELECT user_id INTO v_user_id FROM system_users WHERE username = 'ops_b6';
  SELECT COUNT(*) INTO v_before FROM slot_requests WHERE requested_by = v_user_id;
  DELETE FROM system_users WHERE user_id = v_user_id;
  SELECT COUNT(*) INTO v_after FROM slot_requests WHERE requested_by IS NULL;
  DBMS_OUTPUT.PUT_LINE('SET NULL : user ops_b6 deleted; ' || v_before
                       || ' requests kept, requests with NULL requester now ' || v_after);

  -- 4) NO ACTION (Oracle default): airline with flights cannot be deleted
  BEGIN
    DELETE FROM airlines WHERE carrier_code = 'AA';
    DBMS_OUTPUT.PUT_LINE('NO ACTION: FAIL - airline was deleted');
  EXCEPTION
    WHEN e_child_found THEN
      DBMS_OUTPUT.PUT_LINE('NO ACTION: delete of airline AA rejected -> ' || SQLERRM);
  END;

  ROLLBACK TO cascade_demo;
  DBMS_OUTPUT.PUT_LINE('All demo changes rolled back.');
END;
/
SELECT COUNT(*) flights_after_rollback FROM flight_schedules;
SPOOL OFF
