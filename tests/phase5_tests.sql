-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : tests/phase5_tests.sql
-- Purpose : Phase V tests: normal, edge and invalid cases for every subprogram, plus a rollback proof. Results go to TEST_RESULTS and tests/results/phase5_tests.txt.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220 PAGESIZE 200
SPOOL tests/results/phase5_tests.txt
BEGIN EXECUTE IMMEDIATE 'DROP TABLE test_results PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE TABLE test_results (
  test_no   NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_test_results PRIMARY KEY,
  object    VARCHAR2(40), case_type VARCHAR2(8), description VARCHAR2(120),
  expected  VARCHAR2(120), actual VARCHAR2(400), result VARCHAR2(4),
  run_at    TIMESTAMP DEFAULT SYSTIMESTAMP);

DECLARE
  v_flight  NUMBER; v_req NUMBER; v_slot NUMBER; v_res VARCHAR2(20); v_gate NUMBER;
  v_time    DATE;   v_shift PLS_INTEGER; v_old VARCHAR2(20); v_rel PLS_INTEGER;
  v_heavy   NUMBER; v_light NUMBER; v_atc NUMBER; v_ops NUMBER; v_rw NUMBER; v_rwm NUMBER;
  v_before  NUMBER; v_after NUMBER; v_txt VARCHAR2(400);

  PROCEDURE rec(p_obj VARCHAR2, p_type VARCHAR2, p_desc VARCHAR2, p_exp VARCHAR2, p_act VARCHAR2) IS
    v_ok VARCHAR2(4) := CASE WHEN p_act LIKE p_exp || '%' THEN 'PASS' ELSE 'FAIL' END;
  BEGIN
    INSERT INTO test_results (object, case_type, description, expected, actual, result)
    VALUES (p_obj, p_type, p_desc, p_exp, SUBSTR(p_act, 1, 400), v_ok);
  END;
  FUNCTION err RETURN VARCHAR2 IS BEGIN RETURN 'ORA' || SQLCODE || ' ' || SQLERRM; END;
BEGIN
  SAVEPOINT all_tests;
  SELECT user_id INTO v_atc FROM system_users WHERE username = 'atc_01';
  SELECT user_id INTO v_ops FROM system_users WHERE username = 'ops_b6';
  SELECT runway_id INTO v_rw  FROM runways WHERE runway_code = '13R/31L';
  SELECT runway_id INTO v_rwm FROM runways WHERE runway_code = '04R/22L';
  SELECT MIN(fs.flight_id) INTO v_heavy FROM flight_schedules fs JOIN aircraft a ON a.aircraft_id = fs.aircraft_id
    JOIN aircraft_types t ON t.aircraft_type_id = a.aircraft_type_id WHERE t.wake_category = 'H';

  -- fn_get_wake_category
  rec('fn_get_wake_category', 'NORMAL', 'heavy aircraft flight', 'H', fn_get_wake_category(v_heavy));
  SELECT MIN(flight_id) INTO v_flight FROM flight_schedules WHERE aircraft_id IS NULL;
  rec('fn_get_wake_category', 'EDGE', 'unknown aircraft -> default', 'M', fn_get_wake_category(v_flight));
  BEGIN v_txt := fn_get_wake_category(-1); rec('fn_get_wake_category','INVALID','missing flight','ORA-20104',v_txt);
  EXCEPTION WHEN OTHERS THEN rec('fn_get_wake_category','INVALID','missing flight','ORA-20104',err); END;

  -- fn_calculate_wake_buffer
  rec('fn_calculate_wake_buffer', 'NORMAL', 'H leader -> L follower', '3', fn_calculate_wake_buffer('H','L'));
  rec('fn_calculate_wake_buffer', 'EDGE', 'same category M -> M (minimum)', '1', fn_calculate_wake_buffer('M','M'));
  BEGIN v_txt := fn_calculate_wake_buffer('X','M'); rec('fn_calculate_wake_buffer','INVALID','category X','ORA-20105',v_txt);
  EXCEPTION WHEN OTHERS THEN rec('fn_calculate_wake_buffer','INVALID','category X','ORA-20105',err); END;

  -- fn_check_slot_conflict (uses an existing slot)
  -- first active slot whose previous minute is free, so the EDGE case below is always valid
  SELECT runway_id, slot_start INTO v_rw, v_time FROM (
    SELECT s.runway_id, s.slot_start FROM runway_slots s
     WHERE s.slot_status = 'ACTIVE'
       AND NOT EXISTS (SELECT 1 FROM runway_slots q
                        WHERE q.runway_id = s.runway_id AND q.slot_status = 'ACTIVE'
                          AND q.slot_start < s.slot_start AND q.slot_end > s.slot_start - 1/1440)
     ORDER BY s.slot_id)
   WHERE ROWNUM = 1;
  rec('fn_check_slot_conflict', 'NORMAL', 'same minute as an active slot', 'Y', fn_check_slot_conflict(v_rw, v_time, v_time + 1/1440));
  rec('fn_check_slot_conflict', 'EDGE', 'window ends exactly when slot starts', 'N', fn_check_slot_conflict(v_rw, v_time - 1/1440, v_time));
  BEGIN v_txt := fn_check_slot_conflict(v_rw, v_time, v_time - 1/1440); rec('fn_check_slot_conflict','INVALID','end before start','ORA-20105',v_txt);
  EXCEPTION WHEN OTHERS THEN rec('fn_check_slot_conflict','INVALID','end before start','ORA-20105',err); END;

  -- fn_is_runway_suitable
  rec('fn_is_runway_suitable', 'NORMAL', 'M aircraft on long open runway', 'Y', fn_is_runway_suitable(v_rw, 'M'));
  rec('fn_is_runway_suitable', 'EDGE', 'H aircraft on 2560 m runway (max M)', 'N', fn_is_runway_suitable(v_rwm, 'H'));
  BEGIN v_txt := fn_is_runway_suitable(-1, 'M'); rec('fn_is_runway_suitable','INVALID','missing runway','ORA-20104',v_txt);
  EXCEPTION WHEN OTHERS THEN rec('fn_is_runway_suitable','INVALID','missing runway','ORA-20104',err); END;

  -- sp_register_flight
  sp_register_flight('B6', 9999, 'N653JB', 'JFK', 'SFO', DATE '2013-07-08' + 10/24, 2586, v_flight);
  rec('sp_register_flight', 'NORMAL', 'new flight B6 9999', 'OK', CASE WHEN v_flight > 0 THEN 'OK id ' || v_flight END);
  BEGIN sp_register_flight('B6', 9999, 'N653JB', 'JFK', 'SFO', DATE '2013-07-08' + 10/24, 2586, v_req);
    rec('sp_register_flight','EDGE','same flight twice','ORA-20105','accepted');
  EXCEPTION WHEN OTHERS THEN rec('sp_register_flight','EDGE','same flight twice','ORA-20105',err); END;
  BEGIN sp_register_flight('ZZ', 1, NULL, 'JFK', 'SFO', SYSDATE, 100, v_req);
    rec('sp_register_flight','INVALID','unknown airline ZZ','ORA-20104','accepted');
  EXCEPTION WHEN OTHERS THEN rec('sp_register_flight','INVALID','unknown airline ZZ','ORA-20104',err); END;

  -- pkg_runway_mgmt.submit_request + assign_slot (normal, then invalid duplicate)
  pkg_runway_mgmt.submit_request(v_flight, v_ops, DATE '2013-07-08' + 10/24, NULL, v_req);
  rec('pkg.submit_request', 'NORMAL', 'request for new flight', 'OK', CASE WHEN v_req > 0 THEN 'OK id ' || v_req END);
  BEGIN pkg_runway_mgmt.submit_request(v_flight, v_ops, DATE '2013-07-08' + 10/24, NULL, v_slot);
    rec('pkg.submit_request','INVALID','second open request','ORA-20105','accepted');
  EXCEPTION WHEN OTHERS THEN rec('pkg.submit_request','INVALID','second open request','ORA-20105',err); END;
  pkg_runway_mgmt.assign_slot(v_req, NULL, 'N', 15, v_slot, v_res);
  rec('pkg.assign_slot', 'NORMAL', 'free time -> approved', 'APPROVED', v_res);
  BEGIN pkg_runway_mgmt.assign_slot(v_req, NULL, 'N', 15, v_slot, v_res);
    rec('pkg.assign_slot','INVALID','allocate an approved request again','ORA-20105',v_res);
  EXCEPTION WHEN OTHERS THEN rec('pkg.assign_slot','INVALID','allocate an approved request again','ORA-20105',err); END;

  -- sp_propose_slot_time (IN OUT): wanted time is taken -> moved forward
  SELECT runway_id, slot_start INTO v_rw, v_time FROM runway_slots WHERE slot_id = v_slot;
  v_txt := TO_CHAR(v_time, 'HH24:MI');
  sp_propose_slot_time(v_rw, 'L', v_time, 15, v_shift);
  rec('sp_propose_slot_time', 'NORMAL', 'L behind slot at ' || v_txt || ' moves forward', 'MOVED', CASE WHEN v_shift > 0 THEN 'MOVED ' || v_shift || ' min to ' || TO_CHAR(v_time,'HH24:MI') END);
  v_time := DATE '2013-07-03' + 8/24;
  sp_propose_slot_time(v_rw, 'M', v_time, 0, v_shift);
  rec('sp_propose_slot_time', 'EDGE', 'max shift 0 at busy hour', 'NONE', CASE WHEN v_shift IS NULL THEN 'NONE (no move allowed)' ELSE 'MOVED ' || v_shift END);
  BEGIN v_time := SYSDATE; sp_propose_slot_time(v_rwm, 'H', v_time, 15, v_shift);
    rec('sp_propose_slot_time','INVALID','heavy on short runway','ORA-20103','accepted');
  EXCEPTION WHEN OTHERS THEN rec('sp_propose_slot_time','INVALID','heavy on short runway','ORA-20103',err); END;

  -- assign_slot override (ATC) and refused override (airline officer)
  sp_register_flight('AA', 9998, 'N324AA', 'JFK', 'LAX', DATE '2013-07-08' + 10/24 + 1/1440, 2475, v_light);
  pkg_runway_mgmt.submit_request(v_light, v_ops, DATE '2013-07-08' + 10/24 + 1/1440, NULL, v_req);
  -- Trigger: direct INSERT (bypassing the package) at the same minute as an existing slot
  BEGIN
    INSERT INTO runway_slots (request_id, runway_id, slot_start, slot_end)
    SELECT v_req, runway_id, slot_start, slot_end FROM runway_slots WHERE slot_id = v_slot;
    rec('trg_runway_slots_rules','INVALID','double booking by direct INSERT','ORA-20101','accepted');
  EXCEPTION WHEN OTHERS THEN rec('trg_runway_slots_rules','INVALID','double booking by direct INSERT','ORA-20101',err); END;
  BEGIN pkg_runway_mgmt.assign_slot(v_req, v_ops, 'Y', 15, v_slot, v_res);
    rec('pkg.assign_slot','INVALID','override by airline officer','ORA-20105',v_res);
  EXCEPTION WHEN OTHERS THEN rec('pkg.assign_slot','INVALID','override by airline officer','ORA-20105',err); END;
  pkg_runway_mgmt.assign_slot(v_req, v_atc, 'Y', 15, v_slot, v_res);
  rec('pkg.assign_slot', 'EDGE', 'ATC override 1 min behind other aircraft', 'APPROVED', v_res);

  -- assign_gate (IN OUT) normal + invalid
  v_gate := NULL; pkg_runway_mgmt.assign_gate(v_flight, v_atc, v_gate);
  rec('pkg.assign_gate', 'NORMAL', 'system picks a gate', 'OK', CASE WHEN v_gate IS NOT NULL THEN 'OK gate ' || v_gate END);
  BEGIN v_gate := v_gate; pkg_runway_mgmt.assign_gate(v_flight, v_atc, v_gate);
    rec('pkg.assign_gate','EDGE','same gate, same window again','ORA-20107','accepted');
  EXCEPTION WHEN OTHERS THEN rec('pkg.assign_gate','EDGE','same gate, same window again','ORA-20107',err); END;

  -- pkg.cancel_slot normal + invalid
  pkg_runway_mgmt.cancel_slot(v_req, 'test');
  SELECT request_status INTO v_txt FROM slot_requests WHERE request_id = v_req;
  rec('pkg.cancel_slot', 'NORMAL', 'logical delete of request', 'CANCELLED', v_txt);
  BEGIN pkg_runway_mgmt.cancel_slot(v_req, 'again');
    rec('pkg.cancel_slot','INVALID','cancel twice','ORA-20104','accepted');
  EXCEPTION WHEN OTHERS THEN rec('pkg.cancel_slot','INVALID','cancel twice','ORA-20104',err); END;

  -- sp_set_runway_status (OUT) normal + invalid
  sp_set_runway_status(v_rwm, 'MAINTENANCE', DATE '2013-07-07' + 20/24, v_old, v_rel);
  rec('sp_set_runway_status', 'NORMAL', 'close 04R/22L from 7 Jul 20:00', 'OPEN', v_old || ' -> MAINTENANCE, released ' || v_rel);
  BEGIN sp_set_runway_status(v_rwm, 'BROKEN', SYSDATE, v_old, v_rel);
    rec('sp_set_runway_status','INVALID','status BROKEN','ORA-20105','accepted');
  EXCEPTION WHEN OTHERS THEN rec('sp_set_runway_status','INVALID','status BROKEN','ORA-20105',err); END;

  -- sp_update_flight_status: transaction ROLLBACK proof (fails part-way -> nothing changed)
  SELECT COUNT(*) INTO v_before FROM slot_requests WHERE flight_id = v_flight AND request_status = 'APPROVED';
  BEGIN sp_update_flight_status(v_flight, 'LOST');
    rec('sp_update_flight_status','INVALID','status LOST','ORA-20105','accepted');
  EXCEPTION WHEN OTHERS THEN rec('sp_update_flight_status','INVALID','status LOST','ORA-20105',err); END;
  SELECT COUNT(*) INTO v_after FROM slot_requests WHERE flight_id = v_flight AND request_status = 'APPROVED';
  rec('transaction', 'EDGE', 'failed update left data unchanged', 'UNCHANGED',
      CASE WHEN v_before = v_after THEN 'UNCHANGED (' || v_after || ' approved request)' ELSE 'CHANGED' END);
  sp_update_flight_status(v_flight, 'CANCELLED');
  SELECT request_status INTO v_txt FROM slot_requests WHERE flight_id = v_flight;
  rec('sp_update_flight_status', 'NORMAL', 'cancel flight cascades to request', 'CANCELLED', v_txt);

  -- keep the recorded results, undo every test change
  DECLARE
    TYPE t_res IS TABLE OF test_results%ROWTYPE; v_keep t_res;
  BEGIN
    SELECT * BULK COLLECT INTO v_keep FROM test_results;
    ROLLBACK TO all_tests;
    FORALL i IN 1 .. v_keep.COUNT
      INSERT INTO test_results (object, case_type, description, expected, actual, result, run_at)
      VALUES (v_keep(i).object, v_keep(i).case_type, v_keep(i).description, v_keep(i).expected,
              v_keep(i).actual, v_keep(i).result, v_keep(i).run_at);
  END;
  COMMIT;
END;
/
COLUMN object FORMAT A24
COLUMN description FORMAT A38
COLUMN expected FORMAT A10
COLUMN actual FORMAT A70 TRUNC
SELECT test_no, object, case_type, description, expected, actual, result FROM test_results ORDER BY test_no;
SELECT result, COUNT(*) FROM test_results GROUP BY result;
SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb, TO_CHAR(SYSDATE,'YYYY-MM-DD HH24:MI') run_at FROM dual;
SPOOL OFF
