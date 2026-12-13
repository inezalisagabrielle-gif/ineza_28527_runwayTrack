-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/triggers/22_trg_dml_guard_simple.sql
-- Purpose : Phase VI: simple statement-level triggers - block INSERT/UPDATE/DELETE on weekdays and holidays on every protected table.
-- =====================================================================
-- One statement-level trigger per table: the rule is checked once per statement
-- (not once per row) and fires BEFORE any row is changed.
DECLARE
  TYPE t_tabs IS TABLE OF VARCHAR2(30);
  v_tabs t_tabs := t_tabs('AIRLINES', 'AIRCRAFT', 'RUNWAYS', 'GATES',
                          'FLIGHT_SCHEDULES', 'SLOT_REQUESTS', 'GATE_ASSIGNMENTS');
BEGIN
  FOR i IN 1 .. v_tabs.COUNT LOOP
    EXECUTE IMMEDIATE
      'CREATE OR REPLACE TRIGGER trg_' || LOWER(v_tabs(i)) || '_guard' || CHR(10) ||
      'BEFORE INSERT OR UPDATE OR DELETE ON ' || v_tabs(i) || CHR(10) ||
      'BEGIN' || CHR(10) ||
      '  pkg_dml_guard.check_dml(''' || v_tabs(i) || ''',' || CHR(10) ||
      '    CASE WHEN INSERTING THEN ''INSERT'' WHEN UPDATING THEN ''UPDATE'' ELSE ''DELETE'' END);' || CHR(10) ||
      'END;';
  END LOOP;
END;
/
COLUMN trigger_name FORMAT A32
COLUMN table_name FORMAT A20
COLUMN triggering_event FORMAT A28
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers WHERE trigger_name LIKE '%\_GUARD' ESCAPE '\' ORDER BY table_name;
