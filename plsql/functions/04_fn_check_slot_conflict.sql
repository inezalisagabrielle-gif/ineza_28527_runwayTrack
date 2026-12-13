-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/functions/04_fn_check_slot_conflict.sql
-- Purpose : VALIDATION function: does a time window overlap an ACTIVE slot on the runway (double booking)? Returns Y/N.
-- =====================================================================
-- Returns VARCHAR2 'Y'/'N' instead of BOOLEAN so it can also be used in SQL
-- (BOOLEAN in SQL only exists from Oracle 23ai).
-- Called from: sp_propose_slot_time, trg_runway_slots_rules, the APEX/Streamlit app.
CREATE OR REPLACE FUNCTION fn_check_slot_conflict (
  p_runway_id       IN runway_slots.runway_id%TYPE,
  p_slot_start      IN runway_slots.slot_start%TYPE,
  p_slot_end        IN runway_slots.slot_end%TYPE,
  p_exclude_slot_id IN runway_slots.slot_id%TYPE DEFAULT NULL
) RETURN VARCHAR2
IS
  v_count PLS_INTEGER;
BEGIN
  IF p_runway_id IS NULL OR p_slot_start IS NULL OR p_slot_end IS NULL OR p_slot_end <= p_slot_start THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
      'Runway and a time window with end after start are required.');
  END IF;

  SELECT COUNT(*) INTO v_count
    FROM runway_slots
   WHERE runway_id   = p_runway_id
     AND slot_status = 'ACTIVE'
     AND slot_start  < p_slot_end          -- two windows overlap when each one
     AND slot_end    > p_slot_start        -- starts before the other ends
     AND slot_id    <> NVL(p_exclude_slot_id, -1);

  RETURN CASE WHEN v_count > 0 THEN 'Y' ELSE 'N' END;
END fn_check_slot_conflict;
/
SHOW ERRORS
