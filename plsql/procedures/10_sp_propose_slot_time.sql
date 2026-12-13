-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/procedures/10_sp_propose_slot_time.sql
-- Purpose : IN OUT example: move a proposed slot time forward to the first conflict-free, safely separated minute on one runway.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_propose_slot_time (
  p_runway_id     IN     runways.runway_id%TYPE,
  p_wake_category IN     aircraft_types.wake_category%TYPE,
  p_slot_time     IN OUT DATE,              -- in: wanted time, out: first safe time
  p_max_shift_min IN     PLS_INTEGER DEFAULT pkg_runway_const.c_auto_shift_min,
  p_shift_min     OUT    PLS_INTEGER        -- minutes moved, NULL if none found
) IS
  v_try DATE;
BEGIN
  IF p_slot_time IS NULL OR p_max_shift_min < 0 THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'A slot time and a positive shift are required.');
  END IF;
  IF fn_is_runway_suitable(p_runway_id, p_wake_category) = 'N' THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_runway_unusable,
      'Runway ' || p_runway_id || ' is not open or too short for a ' || p_wake_category || ' aircraft.');
  END IF;

  p_shift_min := NULL;
  FOR m IN 0 .. p_max_shift_min LOOP
    v_try := p_slot_time + m / 1440;
    IF fn_check_slot_conflict(p_runway_id, v_try, v_try + pkg_runway_const.c_slot_minutes / 1440) = 'N'
       AND fn_check_wake_separation(p_runway_id, v_try, p_wake_category) IS NULL THEN
      p_slot_time := v_try;
      p_shift_min := m;
      RETURN;
    END IF;
  END LOOP;
  -- no safe minute: p_slot_time keeps the wanted time, p_shift_min stays NULL
END sp_propose_slot_time;
/
SHOW ERRORS
