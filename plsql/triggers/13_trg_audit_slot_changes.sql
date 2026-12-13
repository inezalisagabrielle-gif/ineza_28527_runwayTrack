-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/triggers/13_trg_audit_slot_changes.sql
-- Purpose : Row trigger: every UPDATE or DELETE of a runway slot is written to SLOT_AUDIT_LOGS.
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_audit_slot_changes
AFTER UPDATE OR DELETE ON runway_slots
FOR EACH ROW
DECLARE
  v_details slot_audit_logs.details%TYPE;
BEGIN
  IF DELETING THEN
    v_details := 'Deleted slot at ' || TO_CHAR(:OLD.slot_start, 'YYYY-MM-DD HH24:MI');
  ELSE
    v_details := 'Was ' || TO_CHAR(:OLD.slot_start, 'HH24:MI') || '/' || :OLD.slot_status ||
                 ' now ' || TO_CHAR(:NEW.slot_start, 'HH24:MI') || '/' || :NEW.slot_status;
  END IF;
  INSERT INTO slot_audit_logs (event_type, request_id, slot_id, runway_id, details)
  VALUES ('SLOT_CHANGED', :OLD.request_id, :OLD.slot_id, :OLD.runway_id, v_details);
END;
/
SHOW ERRORS
