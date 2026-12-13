-- Run from the repository root as ineza_admin: @plsql/run_phase6.sql
@plsql/triggers/20_holidays_and_audit_tables.sql
@plsql/triggers/21_pkg_dml_guard.sql
@plsql/triggers/22_trg_dml_guard_simple.sql
@plsql/triggers/23_trg_runway_slots_guard.sql
@plsql/security/24_roles_and_users.sql
@plsql/security/25_sp_search_flights.sql
SELECT object_type, object_name, status FROM user_objects WHERE status <> 'VALID';
