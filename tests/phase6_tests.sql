-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : tests/phase6_tests.sql
-- Purpose : Phase VI tests: weekday/weekend/holiday rule, audit of every attempt, clear messages, SQL injection. Run as ineza_admin.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220 PAGESIZE 200
SPOOL tests/results/phase6_tests.txt
SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb, USER, TO_CHAR(SYSDATE,'YYYY-MM-DD HH24:MI Dy') real_now FROM dual;
-- The rule depends on today's date. To test every case on any day, the session
-- simulates a date with pkg_dml_guard.set_test_date (owner-only package).
DECLARE
  v_start TIMESTAMP := SYSTIMESTAMP;
  PROCEDURE try(p_label VARCHAR2, p_date DATE, p_sql VARCHAR2, p_expect VARCHAR2) IS
    v_got VARCHAR2(400);
  BEGIN
    pkg_dml_guard.set_test_date(p_date);
    SAVEPOINT t;
    BEGIN
      EXECUTE IMMEDIATE p_sql;
      v_got := 'ALLOWED (' || SQL%ROWCOUNT || ' rows)';
    EXCEPTION WHEN OTHERS THEN v_got := 'DENIED ' || SQLERRM;
    END;
    ROLLBACK TO t;   -- test data never kept
    DBMS_OUTPUT.PUT_LINE(CASE WHEN v_got LIKE p_expect || '%' THEN 'PASS ' ELSE 'FAIL ' END
      || RPAD(p_label, 44) || TO_CHAR(p_date, 'Dy DD-Mon-YYYY', 'NLS_DATE_LANGUAGE=ENGLISH') || '  ' || v_got);
  END;
BEGIN
  try('INSERT on a weekday (Monday)',      DATE '2026-12-14',
      'INSERT INTO airlines (carrier_code, airline_name) VALUES (''RW'', ''RwandAir Test'')', 'DENIED');
  try('UPDATE on a weekday (Wednesday)',   DATE '2026-12-16',
      'UPDATE runways SET length_m = length_m WHERE runway_code = ''04L/22R''', 'DENIED');
  try('DELETE on a weekday (Friday)',      DATE '2026-12-18',
      'DELETE FROM gate_assignments WHERE ROWNUM = 1', 'DENIED');
  try('UPDATE slots (compound) on weekday',DATE '2026-12-15',
      'UPDATE runway_slots SET slot_status = slot_status WHERE ROWNUM <= 3', 'DENIED');
  try('INSERT on a weekend (Saturday)',    DATE '2026-12-19',
      'INSERT INTO airlines (carrier_code, airline_name) VALUES (''RW'', ''RwandAir Test'')', 'ALLOWED');
  try('UPDATE slots (compound) on weekend',DATE '2026-12-20',
      'UPDATE runway_slots SET slot_status = slot_status WHERE ROWNUM <= 3', 'ALLOWED');
  try('INSERT on a holiday (Sat Boxing Day)', DATE '2026-12-26',
      'INSERT INTO airlines (carrier_code, airline_name) VALUES (''RW'', ''RwandAir Test'')', 'DENIED');
  try('INSERT on a holiday (Sat 2 Jan, year end)', DATE '2027-01-02',
      'INSERT INTO airlines (carrier_code, airline_name) VALUES (''RW'', ''RwandAir Test'')', 'DENIED');
  pkg_dml_guard.clear_test_date;
  DBMS_OUTPUT.PUT_LINE('Restriction function on real date: ' || NVL(pkg_dml_guard.fn_restriction_reason, 'allowed (weekend, no holiday)'));
END;
/

PROMPT Every attempt above is in the audit log, with the user's name:
COLUMN db_user FORMAT A12
COLUMN table_name FORMAT A16
COLUMN message FORMAT A95 WORD_WRAPPED
SELECT audit_id, db_user, TO_CHAR(action_time,'HH24:MI:SS') at_time, TO_CHAR(rule_date,'Dy DD-Mon') rule_day,
       table_name, operation, result, rows_affected, message
  FROM dml_audit_log ORDER BY audit_id DESC FETCH FIRST 8 ROWS ONLY;

PROMPT SQL injection: unsafe concatenation vs bind variables
DECLARE
  v_attack VARCHAR2(50) := 'B6'' OR ''1''=''1';
  v_unsafe NUMBER; v_safe NUMBER;
  v_cur SYS_REFCURSOR; v_id NUMBER; v_cc VARCHAR2(3); v_no NUMBER; v_dt DATE; v_st VARCHAR2(12);
BEGIN
  -- UNSAFE (demonstration only, never deployed): user text becomes part of the SQL
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM flight_schedules fs JOIN airlines al ON al.airline_id = fs.airline_id
                      WHERE al.carrier_code = ''' || v_attack || '''' INTO v_unsafe;
  -- SAFE: the deployed function binds the value
  v_safe := 0;
  v_cur := fn_search_flights(v_attack);
  LOOP FETCH v_cur INTO v_id, v_cc, v_no, v_dt, v_st; EXIT WHEN v_cur%NOTFOUND; v_safe := v_safe + 1; END LOOP;
  CLOSE v_cur;
  DBMS_OUTPUT.PUT_LINE('Input: ' || v_attack);
  DBMS_OUTPUT.PUT_LINE('Unsafe concatenation returned ' || v_unsafe || ' rows (ALL flights leaked)');
  DBMS_OUTPUT.PUT_LINE(CASE WHEN v_safe = 0 THEN 'PASS ' ELSE 'FAIL ' END ||
                       'fn_search_flights with bind variable returned ' || v_safe || ' rows (attack failed)');
  BEGIN
    v_cur := fn_search_flights('B6', 'flight_number; DROP TABLE airlines');
    DBMS_OUTPUT.PUT_LINE('FAIL injected sort column accepted');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('PASS injected ORDER BY rejected: ' || SQLERRM);
  END;
END;
/
SPOOL OFF
