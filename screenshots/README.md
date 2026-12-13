# Screenshots (evidence)

Take every screenshot on **your own PDB** (`ineza_28527_runway_db`), with the PDB name and the date/time visible.
The spooled text results land in `tests/results/` when you run the scripts.

| File to add | What it must show | Produced by |
|---|---|---|
| phase3_pdb_open.png | PDB open + saved state | `database/setup/05_verify.sql` |
| phase3_admin_connection.png | `SELECT SYS_CONTEXT('USERENV','CON_NAME'), USER, SYSDATE FROM dual` as ineza_admin | SQL Developer |
| phase3_tablespaces.png | EM Express / SQL Developer DBA tablespaces page | EM Express (5527) or SQL Developer DBA panel |
| phase3_archivelog.png | `ARCHIVE LOG LIST` | `04_archive_log.sql` |
| phase4_erd.png | ERD | `docs/design/erd.png` |
| phase4_constraint_tests.png | 15 PASS lines | `database/tests/08_constraint_tests.sql` |
| phase4_cascade.png | CASCADE / SET NULL / NO ACTION lines | `09_cascade_tests.sql` |
| phase4_validation.png | row counts + 0 orphans | `10_validation.sql` |
| phase4_explain_plan.png | FULL scan vs INDEX RANGE SCAN | `queries/02_explain_plan_demo.sql` |
| phase5_compile.png | "no rows selected" for invalid objects / errors | `plsql/run_phase5.sql` |
| phase5_tests.png | TEST_RESULTS table, 34 PASS | `tests/phase5_tests.sql` |
| phase5_analytics.png | window-function results | `plsql/analytics/…` |
| phase6_tests.png | weekday denied / weekend allowed / holiday denied | `tests/phase6_tests.sql` |
| phase6_audit_log.png | DML_AUDIT_LOG rows with user names | `queries/03_audit_log_queries.sql` |
| phase6_sql_injection.png | unsafe 2206 rows vs safe 0 rows | `tests/phase6_tests.sql` |
| phase6_privileges.png | ORA-00942 for intruder_user | `tests/phase6_privilege_test.sql` |
| phase7_app_*.png | each Streamlit page, incl. a DENIED message on a weekday | `innovation/` |
