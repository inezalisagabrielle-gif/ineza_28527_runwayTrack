-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/02_create_user.sql
-- Purpose : Task 2: create the PDB admin user and grant DBA. Run as SYSDBA.
-- =====================================================================
@@00_config.sql
WHENEVER SQLERROR EXIT SQL.SQLCODE
ALTER SESSION SET CONTAINER = &&pdb_name;

-- Lab-only convention: password = first name. Never use weak passwords on a real system.
CREATE USER &&admin_user IDENTIFIED BY "&&admin_pwd";
GRANT DBA TO &&admin_user;
GRANT CREATE SESSION TO &&admin_user;
-- Needed later: external tables (Phase IV) and SQL trace (Phase VI)
GRANT CREATE ANY DIRECTORY TO &&admin_user;
GRANT ALTER SESSION TO &&admin_user;
GRANT EXECUTE ON DBMS_MONITOR TO &&admin_user;

SELECT username, account_status, created FROM dba_users WHERE username = UPPER('&&admin_user');
-- Confirm the connection (take a screenshot of this):
--   CONNECT &&admin_user/<password>@//localhost:1521/&&pdb_name
--   SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb, USER, SYSDATE FROM dual;
