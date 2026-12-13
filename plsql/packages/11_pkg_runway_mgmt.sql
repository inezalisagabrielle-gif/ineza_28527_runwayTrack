-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/packages/11_pkg_runway_mgmt.sql
-- Purpose : Main package: slot request workflow, batch allocation (explicit cursor + BULK COLLECT + FORALL), gates, delay reconciliation.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_runway_mgmt AS
  -- Procedures do NOT commit (the caller decides), except allocate_pending_requests,
  -- which is a batch job and commits after every batch.
  PROCEDURE submit_request (
    p_flight_id      IN  slot_requests.flight_id%TYPE,
    p_requested_by   IN  slot_requests.requested_by%TYPE,
    p_requested_time IN  slot_requests.requested_time%TYPE,
    p_runway_id      IN  slot_requests.runway_id%TYPE DEFAULT NULL,
    p_request_id     OUT slot_requests.request_id%TYPE);

  PROCEDURE assign_slot (
    p_request_id    IN  slot_requests.request_id%TYPE,
    p_approved_by   IN  runway_slots.approved_by%TYPE DEFAULT NULL,
    p_override      IN  runway_slots.override_flag%TYPE DEFAULT 'N',
    p_max_shift_min IN  PLS_INTEGER DEFAULT pkg_runway_const.c_auto_shift_min,
    p_slot_id       OUT runway_slots.slot_id%TYPE,
    p_result        OUT VARCHAR2);              -- APPROVED / FLAGGED / REJECTED

  PROCEDURE cancel_slot (
    p_request_id IN slot_requests.request_id%TYPE,
    p_reason     IN VARCHAR2);

  PROCEDURE assign_gate (
    p_flight_id   IN     gate_assignments.flight_id%TYPE,
    p_assigned_by IN     gate_assignments.assigned_by%TYPE,
    p_gate_id     IN OUT gate_assignments.gate_id%TYPE);   -- NULL in = system chooses

  PROCEDURE allocate_pending_requests (
    p_day      IN  DATE DEFAULT NULL,            -- NULL = all pending requests
    p_approved OUT PLS_INTEGER,
    p_flagged  OUT PLS_INTEGER,
    p_rejected OUT PLS_INTEGER);

  PROCEDURE reconcile_flight_delays (
    p_day     IN  DATE,
    p_updated OUT PLS_INTEGER);

  -- autonomous: keeps a record of a blocked conflict even when the DML is rolled back
  PROCEDURE log_blocked_conflict (
    p_runway_id IN runway_slots.runway_id%TYPE,
    p_slot_id   IN runway_slots.slot_id%TYPE,
    p_details   IN VARCHAR2);
END pkg_runway_mgmt;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_runway_mgmt AS

  -- ---------- PRIVATE helpers (not in the spec, invisible to callers) ----
  PROCEDURE log_event (
    p_event   IN slot_audit_logs.event_type%TYPE,
    p_request IN slot_audit_logs.request_id%TYPE,
    p_slot    IN slot_audit_logs.slot_id%TYPE,
    p_flight  IN slot_audit_logs.flight_id%TYPE,
    p_runway  IN slot_audit_logs.runway_id%TYPE,
    p_details IN slot_audit_logs.details%TYPE) IS
  BEGIN
    INSERT INTO slot_audit_logs (event_type, request_id, slot_id, flight_id, runway_id, details)
    VALUES (p_event, p_request, p_slot, p_flight, p_runway, SUBSTR(p_details, 1, 400));
  END log_event;

  -- earliest safe (runway, time) over all suitable runways, or FALSE
  FUNCTION find_best_slot (
    p_wanted    IN  DATE,
    p_wake      IN  CHAR,
    p_runway_id IN  NUMBER,
    p_max_shift IN  PLS_INTEGER,
    o_runway_id OUT NUMBER,
    o_time      OUT DATE) RETURN BOOLEAN IS
    v_time  DATE;
    v_shift PLS_INTEGER;
  BEGIN
    FOR rw IN (SELECT runway_id FROM runways
                WHERE runway_status = 'OPEN'
                  AND (p_runway_id IS NULL OR runway_id = p_runway_id)
                  AND fn_is_runway_suitable(runway_id, p_wake) = 'Y'
                ORDER BY runway_id) LOOP
      v_time := p_wanted;
      sp_propose_slot_time(rw.runway_id, p_wake, v_time, p_max_shift, v_shift);
      IF v_shift IS NOT NULL AND (o_time IS NULL OR v_time < o_time) THEN
        o_time := v_time;
        o_runway_id := rw.runway_id;
      END IF;
    END LOOP;
    RETURN o_time IS NOT NULL;
  END find_best_slot;

  -- ---------- PUBLIC ----------------------------------------------------
  PROCEDURE submit_request (
    p_flight_id IN slot_requests.flight_id%TYPE, p_requested_by IN slot_requests.requested_by%TYPE,
    p_requested_time IN slot_requests.requested_time%TYPE, p_runway_id IN slot_requests.runway_id%TYPE DEFAULT NULL,
    p_request_id OUT slot_requests.request_id%TYPE) IS
    v_status flight_schedules.flight_status%TYPE;
    v_open   PLS_INTEGER;
  BEGIN
    SELECT flight_status INTO v_status FROM flight_schedules WHERE flight_id = p_flight_id;
    IF v_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'Flight ' || p_flight_id || ' is cancelled.');
    END IF;
    IF p_requested_time IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'A requested time is required.');
    END IF;
    SELECT COUNT(*) INTO v_open FROM slot_requests
     WHERE flight_id = p_flight_id AND request_status IN ('PENDING', 'FLAGGED', 'APPROVED');
    IF v_open > 0 THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
        'Flight ' || p_flight_id || ' already has an open or approved slot request.');
    END IF;

    INSERT INTO slot_requests (flight_id, runway_id, requested_by, requested_time)
    VALUES (p_flight_id, p_runway_id, p_requested_by, p_requested_time)
    RETURNING request_id INTO p_request_id;
    log_event('REQUEST_SUBMITTED', p_request_id, NULL, p_flight_id, p_runway_id,
              'Requested ' || TO_CHAR(p_requested_time, 'YYYY-MM-DD HH24:MI'));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, 'Flight ' || p_flight_id || ' does not exist.');
    WHEN OTHERS THEN
      IF SQLCODE = -2291 THEN
        RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, 'Unknown runway or user for the request.');
      END IF;
      RAISE;
  END submit_request;

  PROCEDURE assign_slot (
    p_request_id IN slot_requests.request_id%TYPE, p_approved_by IN runway_slots.approved_by%TYPE DEFAULT NULL,
    p_override IN runway_slots.override_flag%TYPE DEFAULT 'N',
    p_max_shift_min IN PLS_INTEGER DEFAULT pkg_runway_const.c_auto_shift_min,
    p_slot_id OUT runway_slots.slot_id%TYPE, p_result OUT VARCHAR2) IS
    r_req    slot_requests%ROWTYPE;
    v_wake   aircraft_types.wake_category%TYPE;
    v_runway runways.runway_id%TYPE;
    v_time   DATE;
    v_role   system_users.user_role%TYPE;
    v_reason VARCHAR2(400);
  BEGIN
    SAVEPOINT assign_slot;
    SELECT * INTO r_req FROM slot_requests WHERE request_id = p_request_id FOR UPDATE;
    IF r_req.request_status NOT IN ('PENDING', 'FLAGGED') THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
        'Request ' || p_request_id || ' is ' || r_req.request_status || ' and cannot be allocated.');
    END IF;
    v_wake := fn_get_wake_category(r_req.flight_id);

    IF p_override = 'Y' THEN
      -- manual override by a controller: requested time kept, separation waived
      SELECT user_role INTO v_role FROM system_users WHERE user_id = p_approved_by;
      IF v_role <> 'ATC' THEN
        RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'Only an air traffic controller may override.');
      END IF;
      v_time := r_req.requested_time;
      SELECT MIN(runway_id) INTO v_runway FROM runways
       WHERE runway_status = 'OPEN' AND (r_req.runway_id IS NULL OR runway_id = r_req.runway_id)
         AND fn_is_runway_suitable(runway_id, v_wake) = 'Y'
         AND fn_check_slot_conflict(runway_id, v_time, v_time + pkg_runway_const.c_slot_minutes / 1440) = 'N';
      IF v_runway IS NULL THEN
        RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_slot_conflict,
          'Override refused: every suitable runway is already booked at ' || TO_CHAR(v_time, 'HH24:MI') || '.');
      END IF;
    ELSIF NOT find_best_slot(r_req.requested_time, v_wake, r_req.runway_id, p_max_shift_min, v_runway, v_time) THEN
      -- nothing safe inside the allowed shift: flag for a controller, or reject if a controller already tried
      IF p_max_shift_min < pkg_runway_const.c_max_shift_min THEN
        UPDATE slot_requests SET request_status = 'FLAGGED', decided_at = SYSTIMESTAMP,
               reject_reason = 'No safe slot within ' || p_max_shift_min || ' min; controller review needed'
         WHERE request_id = p_request_id;
        log_event('REQUEST_FLAGGED', p_request_id, NULL, r_req.flight_id, NULL,
                  'No safe slot within ' || p_max_shift_min || ' min of ' || TO_CHAR(r_req.requested_time, 'HH24:MI'));
        p_result := 'FLAGGED';
      ELSE
        v_reason := 'No conflict-free, safely separated slot within ' || p_max_shift_min || ' minutes.';
        UPDATE slot_requests SET request_status = 'REJECTED', reject_reason = v_reason, decided_at = SYSTIMESTAMP
         WHERE request_id = p_request_id;
        log_event('SLOT_REJECTED', p_request_id, NULL, r_req.flight_id, NULL, v_reason);
        p_result := 'REJECTED';
      END IF;
      RETURN;
    END IF;

    INSERT INTO runway_slots (request_id, runway_id, slot_start, slot_end, override_flag, approved_by)
    VALUES (p_request_id, v_runway, v_time, v_time + pkg_runway_const.c_slot_minutes / 1440,
            NVL(p_override, 'N'), p_approved_by)
    RETURNING slot_id INTO p_slot_id;
    UPDATE slot_requests SET request_status = 'APPROVED', runway_id = v_runway,
           reject_reason = NULL, decided_at = SYSTIMESTAMP
     WHERE request_id = p_request_id;
    log_event(CASE WHEN p_override = 'Y' THEN 'SLOT_OVERRIDE' ELSE 'SLOT_APPROVED' END,
              p_request_id, p_slot_id, r_req.flight_id, v_runway,
              'Slot ' || TO_CHAR(v_time, 'HH24:MI') || ' (' || v_wake || '), shift '
              || ROUND((v_time - r_req.requested_time) * 1440) || ' min');
    p_result := 'APPROVED';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      ROLLBACK TO assign_slot;
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found,
        'Request ' || p_request_id || ' or approving user ' || p_approved_by || ' does not exist.');
    WHEN pkg_runway_const.e_slot_conflict OR pkg_runway_const.e_insufficient_separation THEN
      ROLLBACK TO assign_slot;      -- trigger caught a race with another session
      RAISE;
    WHEN OTHERS THEN
      ROLLBACK TO assign_slot;
      RAISE;
  END assign_slot;

  PROCEDURE cancel_slot (p_request_id IN slot_requests.request_id%TYPE, p_reason IN VARCHAR2) IS
    v_flight slot_requests.flight_id%TYPE;
  BEGIN
    SAVEPOINT cancel_slot;
    -- logical delete: rows stay, status becomes CANCELLED (history kept)
    UPDATE slot_requests SET request_status = 'CANCELLED', decided_at = SYSTIMESTAMP
     WHERE request_id = p_request_id AND request_status <> 'CANCELLED'
    RETURNING flight_id INTO v_flight;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found,
        'Request ' || p_request_id || ' does not exist or is already cancelled.');
    END IF;
    UPDATE runway_slots SET slot_status = 'CANCELLED' WHERE request_id = p_request_id AND slot_status = 'ACTIVE';
    log_event('SLOT_CANCELLED', p_request_id, NULL, v_flight, NULL, NVL(p_reason, 'Withdrawn by airline'));
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO cancel_slot;
      RAISE;
  END cancel_slot;

  PROCEDURE assign_gate (
    p_flight_id IN gate_assignments.flight_id%TYPE, p_assigned_by IN gate_assignments.assigned_by%TYPE,
    p_gate_id IN OUT gate_assignments.gate_id%TYPE) IS
    v_dep  DATE;
    v_size aircraft_types.size_category%TYPE;
    v_from DATE;
    v_to   DATE;
  BEGIN
    SELECT fs.sched_dep_time, NVL(at.size_category, 'M') INTO v_dep, v_size
      FROM flight_schedules fs
      LEFT JOIN aircraft ac ON ac.aircraft_id = fs.aircraft_id
      LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id
     WHERE fs.flight_id = p_flight_id;
    v_from := v_dep - pkg_runway_const.c_gate_before_min / 1440;
    v_to   := v_dep + pkg_runway_const.c_gate_after_min / 1440;

    -- chosen gate (or first gate) that is available, big enough and free in the window
    SELECT MIN(g.gate_id) INTO p_gate_id FROM gates g
     WHERE (p_gate_id IS NULL OR g.gate_id = p_gate_id)
       AND g.gate_status = 'AVAILABLE'
       AND INSTR(pkg_runway_const.c_size_order, g.max_size_category) >= INSTR(pkg_runway_const.c_size_order, v_size)
       AND NOT EXISTS (SELECT 1 FROM gate_assignments ga
                        WHERE ga.gate_id = g.gate_id AND ga.assignment_status = 'ACTIVE'
                          AND ga.assigned_from < v_to AND ga.assigned_to > v_from);
    IF p_gate_id IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_no_gate,
        'No free gate large enough (size ' || v_size || ') between ' || TO_CHAR(v_from, 'HH24:MI')
        || ' and ' || TO_CHAR(v_to, 'HH24:MI') || '.');
    END IF;
    INSERT INTO gate_assignments (flight_id, gate_id, assigned_from, assigned_to, assigned_by)
    VALUES (p_flight_id, p_gate_id, v_from, v_to, p_assigned_by);
    log_event('GATE_ASSIGNED', NULL, NULL, p_flight_id, NULL, 'Gate ' || p_gate_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, 'Flight ' || p_flight_id || ' does not exist.');
  END assign_gate;

  PROCEDURE allocate_pending_requests (
    p_day IN DATE DEFAULT NULL, p_approved OUT PLS_INTEGER, p_flagged OUT PLS_INTEGER, p_rejected OUT PLS_INTEGER) IS
    -- EXPLICIT CURSOR over many rows, fetched in batches with BULK COLLECT ... LIMIT
    CURSOR c_pending IS
      SELECT request_id FROM slot_requests
       WHERE request_status = 'PENDING'
         AND (p_day IS NULL OR (requested_time >= TRUNC(p_day) AND requested_time < TRUNC(p_day) + 1))
       ORDER BY requested_time, request_id;
    TYPE t_ids IS TABLE OF slot_requests.request_id%TYPE;
    v_ids    t_ids;
    v_slot   runway_slots.slot_id%TYPE;
    v_result VARCHAR2(10);
  BEGIN
    p_approved := 0; p_flagged := 0; p_rejected := 0;
    OPEN c_pending;
    LOOP
      FETCH c_pending BULK COLLECT INTO v_ids LIMIT pkg_runway_const.c_batch_size;
      EXIT WHEN v_ids.COUNT = 0;
      FOR i IN 1 .. v_ids.COUNT LOOP
        BEGIN
          assign_slot(v_ids(i), NULL, 'N', pkg_runway_const.c_auto_shift_min, v_slot, v_result);
          CASE v_result
            WHEN 'APPROVED' THEN p_approved := p_approved + 1;
            WHEN 'FLAGGED'  THEN p_flagged  := p_flagged  + 1;
            ELSE                 p_rejected := p_rejected + 1;
          END CASE;
        EXCEPTION
          WHEN OTHERS THEN            -- one bad request must not stop the batch
            p_rejected := p_rejected + 1;
            log_event('CONFLICT_BLOCKED', v_ids(i), NULL, NULL, NULL, 'Batch: ' || SQLERRM);
        END;
      END LOOP;
      COMMIT;                         -- batch job: commit each batch
    END LOOP;
    CLOSE c_pending;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_pending%ISOPEN THEN CLOSE c_pending; END IF;
      ROLLBACK;
      RAISE;
  END allocate_pending_requests;

  PROCEDURE reconcile_flight_delays (p_day IN DATE, p_updated OUT PLS_INTEGER) IS
    TYPE t_num IS TABLE OF NUMBER;
    v_flights t_num;
    v_slots   t_num;
    v_delay   t_num;
  BEGIN
    -- BULK COLLECT all flights that left later than their runway slot + tolerance
    SELECT fs.flight_id, rs.slot_id, ROUND((fs.actual_dep_time - rs.slot_start) * 1440)
      BULK COLLECT INTO v_flights, v_slots, v_delay
      FROM runway_slots rs
      JOIN slot_requests sr ON sr.request_id = rs.request_id
      JOIN flight_schedules fs ON fs.flight_id = sr.flight_id
     WHERE rs.slot_status = 'ACTIVE'
       AND rs.slot_start >= TRUNC(p_day) AND rs.slot_start < TRUNC(p_day) + 1
       AND fs.actual_dep_time > rs.slot_start + pkg_runway_const.c_delay_tolerance / 1440
       AND fs.flight_status <> 'DELAYED';

    -- FORALL: one round-trip per array instead of one per row
    FORALL i IN 1 .. v_flights.COUNT
      UPDATE flight_schedules SET flight_status = 'DELAYED' WHERE flight_id = v_flights(i);
    FORALL i IN 1 .. v_flights.COUNT
      INSERT INTO slot_audit_logs (event_type, slot_id, flight_id, details)
      VALUES ('DELAY_RECONCILED', v_slots(i), v_flights(i), 'Left ' || v_delay(i) || ' min after its slot');
    p_updated := v_flights.COUNT;
  END reconcile_flight_delays;

  PROCEDURE log_blocked_conflict (
    p_runway_id IN runway_slots.runway_id%TYPE, p_slot_id IN runway_slots.slot_id%TYPE, p_details IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    log_event('CONFLICT_BLOCKED', NULL, p_slot_id, NULL, p_runway_id, p_details);
    COMMIT;
  END log_blocked_conflict;
END pkg_runway_mgmt;
/
SHOW ERRORS
