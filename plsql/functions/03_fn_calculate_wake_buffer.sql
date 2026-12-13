-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/functions/03_fn_calculate_wake_buffer.sql
-- Purpose : CALCULATION function: minimum minutes a follower must wait behind a leader.
-- =====================================================================
-- Called from: fn_check_wake_separation (which is called by the package and the trigger).
-- RESULT_CACHE: the 9 rules are read thousands of times during batch allocation.
CREATE OR REPLACE FUNCTION fn_calculate_wake_buffer (
  p_leader_category   IN wake_separation_rules.leader_category%TYPE,
  p_follower_category IN wake_separation_rules.follower_category%TYPE
) RETURN wake_separation_rules.min_separation_min%TYPE
  RESULT_CACHE
IS
  v_minutes wake_separation_rules.min_separation_min%TYPE;
BEGIN
  IF p_leader_category IS NULL OR p_follower_category IS NULL
     OR INSTR(pkg_runway_const.c_wake_order, p_leader_category) = 0
     OR INSTR(pkg_runway_const.c_wake_order, p_follower_category) = 0 THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
      'Wake category must be H, M or L (got "' || p_leader_category || '" -> "' || p_follower_category || '").');
  END IF;

  SELECT min_separation_min INTO v_minutes
    FROM wake_separation_rules
   WHERE leader_category = p_leader_category
     AND follower_category = p_follower_category;
  RETURN v_minutes;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found,
      'No separation rule defined for ' || p_leader_category || ' -> ' || p_follower_category || '.');
END fn_calculate_wake_buffer;
/
SHOW ERRORS
