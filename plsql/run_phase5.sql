-- Run from the repository root as ineza_admin: @plsql/run_phase5.sql
@plsql/packages/01_pkg_runway_const.sql
@plsql/functions/02_fn_get_wake_category.sql
@plsql/functions/03_fn_calculate_wake_buffer.sql
@plsql/functions/04_fn_check_slot_conflict.sql
@plsql/functions/05_fn_check_wake_separation.sql
@plsql/functions/06_fn_is_runway_suitable.sql
@plsql/procedures/07_sp_register_flight.sql
@plsql/procedures/08_sp_update_flight_status.sql
@plsql/procedures/09_sp_set_runway_status.sql
@plsql/procedures/10_sp_propose_slot_time.sql
@plsql/packages/11_pkg_runway_mgmt.sql
@plsql/triggers/12_trg_runway_slots_rules.sql
@plsql/triggers/13_trg_audit_slot_changes.sql
PROMPT Compilation proof (must return no rows):
SELECT object_type, object_name, status FROM user_objects WHERE status <> 'VALID';
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
