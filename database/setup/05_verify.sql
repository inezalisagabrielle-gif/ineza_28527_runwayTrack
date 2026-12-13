-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/05_verify.sql
-- Purpose : Task 6: verification queries. Run as SYSDBA or as the admin user.
-- =====================================================================
@@00_config.sql
SPOOL screenshots/phase3_verify_output.txt
ALTER SESSION SET CONTAINER = &&pdb_name;
COLUMN current_pdb FORMAT A30
COLUMN con_name FORMAT A30
SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') run_at,
       SYS_CONTEXT('USERENV', 'CON_NAME') current_pdb FROM dual;

PROMPT 1) The PDB exists and is open
COLUMN name FORMAT A30
SELECT name, open_mode, restricted FROM v$pdbs WHERE name = UPPER('&&pdb_name');
SELECT con_name, state FROM dba_pdb_saved_states WHERE con_name = UPPER('&&pdb_name');

PROMPT 2) Admin user default and temporary tablespaces
COLUMN username FORMAT A20
SELECT username, default_tablespace, temporary_tablespace, account_status
  FROM dba_users WHERE username = UPPER('&&admin_user');
SELECT tablespace_name, DECODE(max_bytes, -1, 'UNLIMITED', max_bytes) quota
  FROM dba_ts_quotas WHERE username = UPPER('&&admin_user');
SELECT granted_role FROM dba_role_privs WHERE grantee = UPPER('&&admin_user');

PROMPT 3) Tablespaces: size, autoextend, max size
COLUMN tablespace_name FORMAT A15
COLUMN file_name FORMAT A60
SELECT tablespace_name, file_name, bytes/1024/1024 size_mb, autoextensible,
       increment_by * (SELECT value FROM v$parameter WHERE name = 'db_block_size')/1024/1024 next_mb,
       maxbytes/1024/1024 max_mb
  FROM dba_data_files WHERE tablespace_name LIKE 'RUNWAY%'
UNION ALL
SELECT tablespace_name, file_name, bytes/1024/1024, autoextensible,
       increment_by * (SELECT value FROM v$parameter WHERE name = 'db_block_size')/1024/1024,
       maxbytes/1024/1024
  FROM dba_temp_files WHERE tablespace_name LIKE 'RUNWAY%';

PROMPT 4) Archive log mode of the database (CDB-wide)
SELECT name cdb_name, log_mode FROM v$database;
SPOOL OFF
