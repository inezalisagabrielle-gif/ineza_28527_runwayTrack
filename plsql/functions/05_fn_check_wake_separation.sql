-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/functions/05_fn_check_wake_separation.sql
-- Purpose : VALIDATION function: is a slot far enough from the aircraft before and after it? Returns NULL when safe, otherwise the reason.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_check_wake_separation (
  p_runway_id       IN runway_slots.runway_id%TYPE,
  p_slot_start      IN runway_slots.slot_start%TYPE,
  p_wake_category   IN aircraft_types.wake_category%TYPE,
  p_exclude_slot_id IN runway_slots.slot_id%TYPE DEFAULT NULL
) RETURN VARCHAR2
IS
  v_window wake_separation_rules.min_separation_min%TYPE;
  v_gap    NUMBER;
  v_need   wake_separation_rules.min_separation_min%TYPE;
BEGIN
  -- only slots closer than the largest rule can violate a rule
  SELECT NVL(MAX(min_separation_min), 0) INTO v_window FROM wake_separation_rules;

  FOR r IN (SELECT rs.slot_id, rs.slot_start,
                   NVL(at.wake_category, pkg_runway_const.c_default_wake) AS wake
              FROM runway_slots rs
              JOIN slot_requests    sr ON sr.request_id = rs.request_id
              JOIN flight_schedules fs ON fs.flight_id  = sr.flight_id
              LEFT JOIN aircraft ac       ON ac.aircraft_id = fs.aircraft_id
              LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id
             WHERE rs.runway_id   = p_runway_id
               AND rs.slot_status = 'ACTIVE'
               AND rs.slot_start BETWEEN p_slot_start - v_window / 1440
                                     AND p_slot_start + v_window / 1440
               AND rs.slot_id <> NVL(p_exclude_slot_id, -1)
             ORDER BY rs.slot_start)
  LOOP
    v_gap := ROUND((p_slot_start - r.slot_start) * 1440, 2);   -- minutes
    IF v_gap >= 0 THEN            -- existing slot is the LEADER
      v_need := fn_calculate_wake_buffer(r.wake, p_wake_category);
      IF v_gap < v_need THEN
        RETURN 'Wake separation: a ' || p_wake_category || ' aircraft needs ' || v_need ||
               ' min behind the ' || r.wake || ' aircraft of slot ' || r.slot_id ||
               ' at ' || TO_CHAR(r.slot_start, 'HH24:MI') || ' (gap ' || v_gap || ' min).';
      END IF;
    ELSE                          -- existing slot is the FOLLOWER
      v_need := fn_calculate_wake_buffer(p_wake_category, r.wake);
      IF -v_gap < v_need THEN
        RETURN 'Wake separation: the ' || r.wake || ' aircraft of slot ' || r.slot_id ||
               ' at ' || TO_CHAR(r.slot_start, 'HH24:MI') || ' needs ' || v_need ||
               ' min behind this ' || p_wake_category || ' aircraft (gap ' || -v_gap || ' min).';
      END IF;
    END IF;
  END LOOP;
  RETURN NULL;
EXCEPTION
  WHEN pkg_runway_const.e_invalid_input OR pkg_runway_const.e_not_found THEN
    RAISE;   -- already has a clear message from fn_calculate_wake_buffer
  WHEN OTHERS THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_unexpected,
      'fn_check_wake_separation failed: ' || SQLERRM);
END fn_check_wake_separation;
/
SHOW ERRORS
