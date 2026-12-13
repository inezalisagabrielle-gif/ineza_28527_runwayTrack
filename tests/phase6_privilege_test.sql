-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : tests/phase6_privilege_test.sql
-- Purpose : Phase VI: prove that users without privileges are blocked. Run in SQL*Plus/SQLcl; it connects as each test user.
-- =====================================================================
-- Usage: sql /nolog @tests/phase6_privilege_test.sql   (asks for passwords)
SET LINESIZE 200
SET EXITCOMMIT OFF
WHENEVER SQLERROR CONTINUE
-- Note: never end a SQL*Plus line with '-' (it means 'continue on next line').
SPOOL tests/results/phase6_privilege_test.txt
PROMPT == intruder_user (CREATE SESSION only) ==
CONNECT intruder_user/"&&intruder_pwd"@&&dsn
SELECT COUNT(*) FROM ineza_admin.runway_slots;
UPDATE ineza_admin.runways SET runway_status = 'CLOSED';
EXEC ineza_admin.pkg_runway_mgmt.cancel_slot(1, 'hack');
PROMPT == airline_viewer (read-only role) ==
CONNECT airline_viewer/"&&viewer_pwd"@&&dsn
SELECT COUNT(*) slots_visible FROM ineza_admin.vw_airline_slot_board;
DELETE FROM ineza_admin.vw_airline_slot_board;
DELETE FROM ineza_admin.runway_slots;
PROMPT == atc_app_user (may call the package, but cannot fake the date or touch tables) ==
CONNECT atc_app_user/"&&atc_app_pwd"@&&dsn
EXEC ineza_admin.pkg_dml_guard.set_test_date(DATE '2026-12-19');
INSERT INTO ineza_admin.runway_slots (request_id, runway_id, slot_start, slot_end) VALUES (1, 1, SYSDATE, SYSDATE + 1/1440);
ROLLBACK;
SHOW USER
SPOOL OFF
