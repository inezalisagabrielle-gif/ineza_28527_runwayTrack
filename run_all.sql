-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System
-- File    : run_all.sql
-- Purpose : Build and test the whole schema (Phases IV-VI) in order.
--           Run from the repository root, connected as ineza_admin to the PDB,
--           AFTER database/setup/01-03 (run as SYSDBA).
--           Run it on a weekend, or the Phase VI rule will (correctly) deny
--           any re-run of the DML tests.
-- =====================================================================
SET ECHO OFF
PROMPT ===== Phase IV: tables, constraints, indexes, views =====
@database/ddl/01_create_tables.sql
@database/ddl/02_constraints.sql
@database/ddl/03_indexes.sql
@database/ddl/04_views.sql
PROMPT ===== Phase IV: staging, cleaning, loading =====
@database/dml/05_staging_load.sql
@database/dml/06_clean.sql
@database/dml/07_load_tables.sql
PROMPT ===== Phase IV: tests =====
@database/tests/08_constraint_tests.sql
@database/tests/09_cascade_tests.sql
@database/tests/10_validation.sql
@queries/01_test_queries.sql
@queries/02_explain_plan_demo.sql
PROMPT ===== Phase V: PL/SQL =====
@plsql/run_phase5.sql
@plsql/run_batch_allocation.sql
@tests/phase5_tests.sql
@plsql/analytics/window_function_analyses.sql
PROMPT ===== Phase VI: rules, auditing, security =====
@plsql/run_phase6.sql
@tests/phase6_tests.sql
@queries/03_audit_log_queries.sql
PROMPT Done. Next: @trace/run_trace.sql and @tests/phase6_privilege_test.sql (see README).
