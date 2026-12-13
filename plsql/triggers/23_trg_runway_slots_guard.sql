-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/triggers/23_trg_runway_slots_guard.sql
-- Purpose : Phase VI: compound trigger on RUNWAY_SLOTS - deny before the statement, count rows, log ALLOWED with the real row count after.
-- =====================================================================
-- Why compound: a simple BEFORE STATEMENT trigger cannot know how many rows
-- the statement changed, and an AFTER ROW trigger would log once per row.
-- One compound trigger shares state (the counter) between the timing points:
-- deny once before any row, count each row, write ONE audit row at the end.
CREATE OR REPLACE TRIGGER trg_runway_slots_guard
FOR INSERT OR UPDATE OR DELETE ON runway_slots
COMPOUND TRIGGER
  g_rows PLS_INTEGER := 0;
  g_op   VARCHAR2(10);

  BEFORE STATEMENT IS
  BEGIN
    g_op := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
    pkg_dml_guard.check_dml('RUNWAY_SLOTS', g_op, p_log_allowed => FALSE);
  END BEFORE STATEMENT;

  AFTER EACH ROW IS
  BEGIN
    g_rows := g_rows + 1;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    pkg_dml_guard.log_attempt('RUNWAY_SLOTS', g_op, 'ALLOWED', g_rows, 'Rule check passed');
  END AFTER STATEMENT;
END trg_runway_slots_guard;
/
SHOW ERRORS
