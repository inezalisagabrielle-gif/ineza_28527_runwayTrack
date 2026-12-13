-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : queries/03_audit_log_queries.sql
-- Purpose : Phase VI: audit log queries (who tried what, allowed vs denied).
-- =====================================================================
SET LINESIZE 200 PAGESIZE 100
COLUMN db_user FORMAT A15
COLUMN message FORMAT A80 WORD_WRAPPED
PROMPT 1) Latest 20 attempts
SELECT audit_id, db_user, TO_CHAR(action_time, 'YYYY-MM-DD HH24:MI:SS') action_time,
       table_name, operation, result, rows_affected, message
  FROM dml_audit_log ORDER BY audit_id DESC FETCH FIRST 20 ROWS ONLY;
PROMPT 2) Denied attempts per user per day
SELECT db_user, TRUNC(action_time) day, COUNT(*) denied
  FROM dml_audit_log WHERE result = 'DENIED' GROUP BY db_user, TRUNC(action_time) ORDER BY day DESC, denied DESC;
PROMPT 3) Allowed vs denied per table and operation
SELECT table_name, operation,
       SUM(CASE WHEN result = 'ALLOWED' THEN 1 ELSE 0 END) allowed,
       SUM(CASE WHEN result = 'DENIED'  THEN 1 ELSE 0 END) denied
  FROM dml_audit_log GROUP BY table_name, operation ORDER BY table_name, operation;
PROMPT 4) Business audit trail: blocked conflicts and overrides
SELECT event_type, COUNT(*) events, MAX(event_time) last_event
  FROM slot_audit_logs GROUP BY event_type ORDER BY events DESC;
SELECT audit_id, event_type, runway_id, slot_id, performed_by, details
  FROM slot_audit_logs WHERE event_type IN ('CONFLICT_BLOCKED', 'SLOT_OVERRIDE')
 ORDER BY audit_id DESC FETCH FIRST 10 ROWS ONLY;
