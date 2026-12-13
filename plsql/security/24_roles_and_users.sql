-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/security/24_roles_and_users.sql
-- Purpose : Phase VI access control: roles with least privilege; app users can only call the package and read views. Run as ineza_admin (DBA).
-- =====================================================================
-- Passwords are asked for at run time, never stored in the repository.
CREATE ROLE runway_readonly_role;
CREATE ROLE runway_atc_role;

GRANT SELECT ON vw_airline_slot_board TO runway_readonly_role;
GRANT SELECT ON vw_daily_runway_summary TO runway_readonly_role;

GRANT runway_readonly_role TO runway_atc_role;
GRANT SELECT ON vw_slot_timeline TO runway_atc_role;
GRANT SELECT ON vw_conflict_alerts TO runway_atc_role;
-- rules are enforced inside the package; no table DML is granted
GRANT EXECUTE ON pkg_runway_mgmt TO runway_atc_role;
-- deliberately NOT granted: pkg_dml_guard (cannot fake the date), any INSERT/UPDATE/DELETE on tables

CREATE USER atc_app_user IDENTIFIED BY "&&atc_app_pwd" DEFAULT TABLESPACE runway_data QUOTA 0 ON runway_data;
GRANT CREATE SESSION, runway_atc_role TO atc_app_user;
CREATE USER airline_viewer IDENTIFIED BY "&&viewer_pwd" DEFAULT TABLESPACE runway_data QUOTA 0 ON runway_data;
GRANT CREATE SESSION, runway_readonly_role TO airline_viewer;
-- a user with no project privileges, used to prove access is blocked
CREATE USER intruder_user IDENTIFIED BY "&&intruder_pwd";
GRANT CREATE SESSION TO intruder_user;

SELECT grantee, privilege, table_name FROM user_tab_privs_made ORDER BY grantee, table_name;
