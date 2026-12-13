-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/procedures/09_sp_set_runway_status.sql
-- Purpose : Open/close a runway (IN), return old status and number of released slots (OUT); released requests go back to PENDING.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_set_runway_status (
  p_runway_id      IN  runways.runway_id%TYPE,
  p_new_status     IN  runways.runway_status%TYPE,
  p_effective_from IN  DATE,
  p_old_status     OUT runways.runway_status%TYPE,
  p_slots_released OUT PLS_INTEGER
) IS
BEGIN
  SAVEPOINT sp_set_runway_status;
  SELECT runway_status INTO p_old_status FROM runways WHERE runway_id = p_runway_id FOR UPDATE;
  UPDATE runways SET runway_status = p_new_status WHERE runway_id = p_runway_id;
  p_slots_released := 0;

  IF p_new_status <> 'OPEN' THEN
    -- slots on a closed runway are released and their requests re-queued
    UPDATE slot_requests SET request_status = 'PENDING', runway_id = NULL, decided_at = NULL
     WHERE request_id IN (SELECT request_id FROM runway_slots
                           WHERE runway_id = p_runway_id AND slot_status = 'ACTIVE'
                             AND slot_start >= p_effective_from);
    UPDATE runway_slots SET slot_status = 'CANCELLED'
     WHERE runway_id = p_runway_id AND slot_status = 'ACTIVE' AND slot_start >= p_effective_from;
    p_slots_released := SQL%ROWCOUNT;
    INSERT INTO slot_audit_logs (event_type, runway_id, details)
    VALUES ('SLOT_CANCELLED', p_runway_id, 'Runway set to ' || p_new_status || '; '
            || p_slots_released || ' slots released from ' || TO_CHAR(p_effective_from, 'YYYY-MM-DD HH24:MI'));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, 'Runway ' || p_runway_id || ' does not exist.');
  WHEN OTHERS THEN
    ROLLBACK TO sp_set_runway_status;
    IF SQLCODE = -2290 THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
        'Runway status must be OPEN, CLOSED or MAINTENANCE (got ' || p_new_status || ').');
    END IF;
    RAISE;
END sp_set_runway_status;
/
SHOW ERRORS
