-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/procedures/08_sp_update_flight_status.sql
-- Purpose : Change a flight's status; CANCELLED also cancels its request and slot in ONE transaction (SAVEPOINT).
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_update_flight_status (
  p_flight_id   IN flight_schedules.flight_id%TYPE,
  p_new_status  IN flight_schedules.flight_status%TYPE,
  p_actual_dep  IN flight_schedules.actual_dep_time%TYPE DEFAULT NULL
) IS
  v_old_status flight_schedules.flight_status%TYPE;
BEGIN
  SAVEPOINT sp_update_flight_status;
  SELECT flight_status INTO v_old_status FROM flight_schedules
   WHERE flight_id = p_flight_id FOR UPDATE;

  IF v_old_status = 'CANCELLED' THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
      'Flight ' || p_flight_id || ' is already cancelled and cannot change status.');
  END IF;

  UPDATE flight_schedules
     SET flight_status   = p_new_status,
         actual_dep_time = CASE WHEN p_new_status = 'CANCELLED' THEN NULL
                                ELSE NVL(p_actual_dep, actual_dep_time) END
   WHERE flight_id = p_flight_id;

  IF p_new_status = 'CANCELLED' THEN
    UPDATE runway_slots SET slot_status = 'CANCELLED'
     WHERE slot_status = 'ACTIVE'
       AND request_id IN (SELECT request_id FROM slot_requests WHERE flight_id = p_flight_id);
    UPDATE slot_requests SET request_status = 'CANCELLED', decided_at = SYSTIMESTAMP
     WHERE flight_id = p_flight_id AND request_status IN ('PENDING', 'FLAGGED', 'APPROVED');
    INSERT INTO slot_audit_logs (event_type, flight_id, details)
    VALUES ('SLOT_CANCELLED', p_flight_id, 'Flight cancelled; its requests and slots were released.');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, 'Flight ' || p_flight_id || ' does not exist.');
  WHEN OTHERS THEN
    ROLLBACK TO sp_update_flight_status;      -- all-or-nothing
    IF SQLCODE = -2290 THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'Status "' || p_new_status || '" is not allowed.');
    END IF;
    RAISE;
END sp_update_flight_status;
/
SHOW ERRORS
