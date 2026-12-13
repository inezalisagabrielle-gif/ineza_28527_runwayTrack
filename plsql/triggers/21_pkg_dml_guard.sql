-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/triggers/21_pkg_dml_guard.sql
-- Purpose : Phase VI: weekday/holiday rule - restriction function, autonomous audit logging and the check called by every guard trigger.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_dml_guard AS
  c_err_dml_denied CONSTANT PLS_INTEGER := -20200;
  e_dml_denied EXCEPTION; PRAGMA EXCEPTION_INIT(e_dml_denied, -20200);

  -- the function required by the brief: NULL = allowed, otherwise the reason
  FUNCTION fn_restriction_reason (p_date IN DATE DEFAULT NULL) RETURN VARCHAR2;
  FUNCTION fn_effective_date RETURN DATE;

  -- testing on a normal weekday: simulate another date for THIS session only.
  -- EXECUTE on this package is never granted, so only the schema owner can do it.
  PROCEDURE set_test_date (p_date IN DATE);
  PROCEDURE clear_test_date;

  PROCEDURE log_attempt (p_table IN VARCHAR2, p_operation IN VARCHAR2, p_result IN VARCHAR2,
                         p_rows IN NUMBER DEFAULT NULL, p_message IN VARCHAR2 DEFAULT NULL);
  -- logs DENIED and raises ORA-20200, or returns quietly when allowed
  PROCEDURE check_dml (p_table IN VARCHAR2, p_operation IN VARCHAR2, p_log_allowed IN BOOLEAN DEFAULT TRUE);
END pkg_dml_guard;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_dml_guard AS
  g_test_date DATE;   -- NULL = use the real SYSDATE

  FUNCTION fn_effective_date RETURN DATE IS
  BEGIN
    RETURN TRUNC(NVL(g_test_date, SYSDATE));
  END;

  FUNCTION fn_restriction_reason (p_date IN DATE DEFAULT NULL) RETURN VARCHAR2 IS
    v_day  DATE := TRUNC(NVL(p_date, fn_effective_date));
    v_name holidays.holiday_name%TYPE;
  BEGIN
    -- 'DY' with NLS_DATE_LANGUAGE fixed, so the result does not depend on session language
    IF TO_CHAR(v_day, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') NOT IN ('SAT', 'SUN') THEN
      RETURN 'weekday (' || TO_CHAR(v_day, 'fmDay DD Mon YYYY', 'NLS_DATE_LANGUAGE=ENGLISH') || ')';
    END IF;
    -- holidays of the upcoming month: from today up to the same day next month.
    -- ADD_MONTHS handles month ends (31 Jan -> 28/29 Feb) and the year change (Dec -> Jan).
    SELECT MIN(holiday_name) INTO v_name FROM holidays
     WHERE holiday_date = v_day
       AND holiday_date BETWEEN fn_effective_date AND ADD_MONTHS(fn_effective_date, 1);
    IF v_name IS NOT NULL THEN
      RETURN 'public holiday: ' || v_name || ' (' || TO_CHAR(v_day, 'DD Mon YYYY', 'NLS_DATE_LANGUAGE=ENGLISH') || ')';
    END IF;
    RETURN NULL;
  END fn_restriction_reason;

  PROCEDURE set_test_date (p_date IN DATE) IS BEGIN g_test_date := TRUNC(p_date); END;
  PROCEDURE clear_test_date IS BEGIN g_test_date := NULL; END;

  PROCEDURE log_attempt (p_table IN VARCHAR2, p_operation IN VARCHAR2, p_result IN VARCHAR2,
                         p_rows IN NUMBER DEFAULT NULL, p_message IN VARCHAR2 DEFAULT NULL) IS
    PRAGMA AUTONOMOUS_TRANSACTION;   -- survives the ROLLBACK of a denied statement
  BEGIN
    INSERT INTO dml_audit_log (rule_date, table_name, operation, result, rows_affected, message)
    VALUES (fn_effective_date, p_table, p_operation, p_result, p_rows, SUBSTR(p_message, 1, 400));
    COMMIT;
  END log_attempt;

  PROCEDURE check_dml (p_table IN VARCHAR2, p_operation IN VARCHAR2, p_log_allowed IN BOOLEAN DEFAULT TRUE) IS
    v_reason VARCHAR2(200) := fn_restriction_reason;
    v_msg    VARCHAR2(400);
  BEGIN
    IF v_reason IS NOT NULL THEN
      v_msg := p_operation || ' on ' || p_table || ' denied for ' || SYS_CONTEXT('USERENV','SESSION_USER')
               || ': changes are not allowed on a ' || v_reason || '. Try again on a weekend that is not a holiday.';
      log_attempt(p_table, p_operation, 'DENIED', 0, v_msg);
      RAISE_APPLICATION_ERROR(c_err_dml_denied, v_msg);
    ELSIF p_log_allowed THEN
      log_attempt(p_table, p_operation, 'ALLOWED', NULL, 'Rule check passed');
    END IF;
  END check_dml;
END pkg_dml_guard;
/
SHOW ERRORS
