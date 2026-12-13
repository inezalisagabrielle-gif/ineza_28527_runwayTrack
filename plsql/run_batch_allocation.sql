-- Allocate runway slots for every PENDING request (batch job) and assign gates.
-- Run from the repository root as ineza_admin: @plsql/run_batch_allocation.sql
SET SERVEROUTPUT ON TIMING ON
DECLARE
  v_ok PLS_INTEGER; v_flag PLS_INTEGER; v_rej PLS_INTEGER;
  v_gate gates.gate_id%TYPE; v_gates PLS_INTEGER := 0; v_nogate PLS_INTEGER := 0;
  v_upd PLS_INTEGER;
BEGIN
  pkg_runway_mgmt.allocate_pending_requests(NULL, v_ok, v_flag, v_rej);
  DBMS_OUTPUT.PUT_LINE('Slots approved: ' || v_ok || ', flagged: ' || v_flag || ', rejected: ' || v_rej);

  FOR f IN (SELECT sr.flight_id FROM slot_requests sr WHERE sr.request_status = 'APPROVED'
             AND NOT EXISTS (SELECT 1 FROM gate_assignments g WHERE g.flight_id = sr.flight_id)) LOOP
    BEGIN
      v_gate := NULL;
      pkg_runway_mgmt.assign_gate(f.flight_id, NULL, v_gate);
      v_gates := v_gates + 1;
    EXCEPTION WHEN OTHERS THEN v_nogate := v_nogate + 1;
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Gates assigned: ' || v_gates || ', no free gate: ' || v_nogate);

  FOR d IN 0 .. 6 LOOP
    pkg_runway_mgmt.reconcile_flight_delays(DATE '2013-07-01' + d, v_upd);
  END LOOP;
  COMMIT;
END;
/
SELECT request_status, COUNT(*) FROM slot_requests GROUP BY request_status;
