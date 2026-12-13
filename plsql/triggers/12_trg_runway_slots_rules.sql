-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/triggers/12_trg_runway_slots_rules.sql
-- Purpose : Compound trigger: last line of defence against double booking, unsafe wake separation and unusable runways on RUNWAY_SLOTS.
-- =====================================================================
-- A row-level trigger cannot query RUNWAY_SLOTS while it is being changed
-- (ORA-04091 mutating table). The compound trigger collects the changed rows
-- in AFTER EACH ROW and checks them in AFTER STATEMENT, when the table is stable.
CREATE OR REPLACE TRIGGER trg_runway_slots_rules
FOR INSERT OR UPDATE OF slot_start, slot_end, runway_id, slot_status ON runway_slots
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF runway_slots.slot_id%TYPE;
  g_ids t_ids := t_ids();

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.slot_status = 'ACTIVE' THEN
      g_ids.EXTEND;
      g_ids(g_ids.COUNT) := :NEW.slot_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    r     runway_slots%ROWTYPE;
    v_wk  aircraft_types.wake_category%TYPE;
    v_msg VARCHAR2(400);
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP
      SELECT * INTO r FROM runway_slots WHERE slot_id = g_ids(i);
      SELECT fn_get_wake_category(flight_id) INTO v_wk FROM slot_requests WHERE request_id = r.request_id;

      IF fn_is_runway_suitable(r.runway_id, v_wk) = 'N' THEN
        v_msg := 'Runway ' || r.runway_id || ' is not open or too short for a ' || v_wk || ' aircraft.';
        pkg_runway_mgmt.log_blocked_conflict(r.runway_id, r.slot_id, v_msg);
        RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_runway_unusable, v_msg);
      END IF;
      IF fn_check_slot_conflict(r.runway_id, r.slot_start, r.slot_end, r.slot_id) = 'Y' THEN
        v_msg := 'Double booking: runway ' || r.runway_id || ' is already booked at '
                 || TO_CHAR(r.slot_start, 'YYYY-MM-DD HH24:MI') || '.';
        pkg_runway_mgmt.log_blocked_conflict(r.runway_id, r.slot_id, v_msg);
        RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_slot_conflict, v_msg);
      END IF;
      IF r.override_flag = 'N' THEN
        v_msg := fn_check_wake_separation(r.runway_id, r.slot_start, v_wk, r.slot_id);
        IF v_msg IS NOT NULL THEN
          pkg_runway_mgmt.log_blocked_conflict(r.runway_id, r.slot_id, v_msg);
          RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_separation, v_msg);
        END IF;
      END IF;
    END LOOP;
    g_ids.DELETE;
  END AFTER STATEMENT;
END trg_runway_slots_rules;
/
SHOW ERRORS
