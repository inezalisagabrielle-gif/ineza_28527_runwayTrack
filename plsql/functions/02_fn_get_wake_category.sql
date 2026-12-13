-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/functions/02_fn_get_wake_category.sql
-- Purpose : LOOKUP function: wake-turbulence category (H/M/L) of the aircraft flying a flight.
-- =====================================================================
-- Called from: pkg_runway_mgmt.assign_slot, fn_check_wake_separation, reports.
CREATE OR REPLACE FUNCTION fn_get_wake_category (
  p_flight_id IN flight_schedules.flight_id%TYPE
) RETURN aircraft_types.wake_category%TYPE
IS
  v_wake aircraft_types.wake_category%TYPE;
BEGIN
  SELECT at.wake_category
    INTO v_wake
    FROM flight_schedules fs
    LEFT JOIN aircraft ac       ON ac.aircraft_id = fs.aircraft_id
    LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id
   WHERE fs.flight_id = p_flight_id;
  -- unknown tail number -> default category from the constants package
  RETURN NVL(v_wake, pkg_runway_const.c_default_wake);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found,
      'Flight ' || p_flight_id || ' does not exist.');
END fn_get_wake_category;
/
SHOW ERRORS
