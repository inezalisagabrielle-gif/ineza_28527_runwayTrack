-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/01_create_pdb.sql
-- Purpose : Task 1 + Task 5: create, open and save state of the PDB; EM Express port. Run as SYSDBA in CDB$ROOT.
-- =====================================================================
@@00_config.sql
WHENEVER SQLERROR EXIT SQL.SQLCODE

ALTER SESSION SET CONTAINER = CDB$ROOT;

-- FILE_NAME_CONVERT copies the seed datafiles into a folder named after the PDB.
CREATE PLUGGABLE DATABASE &&pdb_name
  ADMIN USER pdbadm IDENTIFIED BY "&&pdbadm_pwd"
  FILE_NAME_CONVERT = ('pdbseed', '&&pdb_name');

ALTER PLUGGABLE DATABASE &&pdb_name OPEN;

-- Open automatically after the CDB restarts
ALTER PLUGGABLE DATABASE &&pdb_name SAVE STATE;

SELECT name, open_mode, con_id FROM v$pdbs WHERE name = UPPER('&&pdb_name');

-- Task 5: EM Express HTTPS port 55xx (xx = last two digits of 28527 -> 5527).
-- EM Express was removed in Oracle 23ai; on 23ai use SQL Developer's DBA panel.
WHENEVER SQLERROR CONTINUE
ALTER SESSION SET CONTAINER = &&pdb_name;
BEGIN
  DBMS_XDB_CONFIG.SETHTTPSPORT(&&em_port);
  DBMS_OUTPUT.PUT_LINE('EM Express: https://localhost:&&em_port/em');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('EM Express not available here (' || SQLERRM ||
                         ') - use SQL Developer > View > DBA instead.');
END;
/
