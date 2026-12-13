-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/functions/06_fn_is_runway_suitable.sql
-- Purpose : VALIDATION function: is the runway OPEN and long enough for this wake category? Returns Y/N.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_is_runway_suitable (
  p_runway_id     IN runways.runway_id%TYPE,
  p_wake_category IN aircraft_types.wake_category%TYPE
) RETURN VARCHAR2
IS
  v_status runways.runway_status%TYPE;
  v_max    runways.max_wake_category%TYPE;
BEGIN
  SELECT runway_status, max_wake_category INTO v_status, v_max
    FROM runways WHERE runway_id = p_runway_id;

  IF v_status = 'OPEN'
     AND INSTR(pkg_runway_const.c_wake_order, p_wake_category) BETWEEN 1
         AND INSTR(pkg_runway_const.c_wake_order, v_max) THEN
    RETURN 'Y';
  END IF;
  RETURN 'N';
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found,
      'Runway ' || p_runway_id || ' does not exist.');
END fn_is_runway_suitable;
/
SHOW ERRORS
