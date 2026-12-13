-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/tests/08_constraint_tests.sql
-- Purpose : Phase IV Task 3: prove every constraint type works - each statement below must be REJECTED with the Oracle error shown. All changes are rolled back.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SPOOL tests/results/08_constraint_tests.txt
SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb, USER, TO_CHAR(SYSDATE,'YYYY-MM-DD HH24:MI') run_at FROM dual;

DECLARE
  v_pass NUMBER := 0;
  v_fail NUMBER := 0;
  PROCEDURE expect_error(p_label IN VARCHAR2, p_sql IN VARCHAR2, p_code IN NUMBER) IS
  BEGIN
    SAVEPOINT before_test;
    EXECUTE IMMEDIATE p_sql;
    ROLLBACK TO before_test;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_label, 34) || ' statement was accepted!');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO before_test;
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_label, 34) || SUBSTR(SQLERRM, 1, 140));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_label, 34) || 'expected ' || p_code || ' got ' || SQLERRM);
      END IF;
  END;
BEGIN
  expect_error('PRIMARY KEY duplicate',
    'INSERT INTO airlines (airline_id, carrier_code, airline_name) SELECT airline_id, ''ZZ'', ''Dup PK Air'' FROM airlines WHERE carrier_code = ''B6''', -1);
  expect_error('UNIQUE carrier code',
    'INSERT INTO airlines (carrier_code, airline_name) VALUES (''B6'', ''Another JetBlue'')', -1);
  expect_error('UNIQUE composite (runway code)',
    'INSERT INTO runways (airport_id, runway_code, length_m) SELECT airport_id, runway_code, 3000 FROM runways WHERE ROWNUM = 1', -1);
  expect_error('UNIQUE function-based (name case)',
    'INSERT INTO airlines (carrier_code, airline_name) VALUES (''QQ'', ''JETBLUE AIRWAYS'')', -1);
  expect_error('NOT NULL airline name',
    'INSERT INTO airlines (carrier_code, airline_name) VALUES (''QQ'', NULL)', -1400);
  expect_error('FOREIGN KEY missing parent',
    'INSERT INTO aircraft (tail_number, aircraft_type_id) VALUES (''N0TEST'', -99)', -2291);
  expect_error('FOREIGN KEY delete parent (NO ACT)',
    'DELETE FROM airlines WHERE carrier_code = ''B6''', -2292);
  expect_error('CHECK runway status',
    'UPDATE runways SET runway_status = ''BROKEN'' WHERE ROWNUM = 1', -2290);
  expect_error('CHECK wake category',
    'UPDATE aircraft_types SET wake_category = ''X'' WHERE ROWNUM = 1', -2290);
  expect_error('CHECK slot end after start',
    'INSERT INTO runway_slots (request_id, runway_id, slot_start, slot_end) SELECT r.request_id, w.runway_id, SYSDATE, SYSDATE - 1/1440 FROM slot_requests r, runways w WHERE ROWNUM = 1', -2290);
  expect_error('CHECK rejected needs reason',
    'UPDATE slot_requests SET request_status = ''REJECTED'', reject_reason = NULL WHERE ROWNUM = 1', -2290);
  expect_error('CHECK origin <> destination',
    'UPDATE flight_schedules SET dest_airport_id = origin_airport_id WHERE ROWNUM = 1', -2290);
  expect_error('CHECK override needs approver',
    'INSERT INTO runway_slots (request_id, runway_id, slot_start, slot_end, override_flag) SELECT r.request_id, w.runway_id, SYSDATE, SYSDATE + 1/1440, ''Y'' FROM slot_requests r, runways w WHERE ROWNUM = 1', -2290);
  expect_error('VIEW WITH CHECK OPTION',
    'UPDATE vw_open_runways SET runway_status = ''CLOSED'' WHERE ROWNUM = 1', -1402);
  expect_error('VIEW WITH READ ONLY',
    'DELETE FROM vw_airline_slot_board', -42399);
  DBMS_OUTPUT.PUT_LINE('---- ' || v_pass || ' passed, ' || v_fail || ' failed');
END;
/

PROMPT DEFAULT values are applied when a column is left out:
INSERT INTO airlines (carrier_code, airline_name) VALUES ('QQ', 'Default Test Air');
SELECT carrier_code, is_active AS default_is_active FROM airlines WHERE carrier_code = 'QQ';
ROLLBACK;

PROMPT Status of every constraint (all must be ENABLED / VALIDATED):
COLUMN constraint_name FORMAT A42
COLUMN table_name FORMAT A24
SELECT constraint_type, status, validated, COUNT(*) constraints
  FROM user_constraints WHERE table_name NOT LIKE 'BIN$%'
-- types O (read only view) and V (check option view) always show NOT VALIDATED: they protect views, not data
 GROUP BY constraint_type, status, validated ORDER BY constraint_type;
SELECT constraint_name, constraint_type, table_name, status, validated
  FROM user_constraints
 WHERE table_name NOT LIKE 'BIN$%' AND table_name NOT LIKE 'STG%'
 ORDER BY table_name, constraint_type, constraint_name;
SPOOL OFF
