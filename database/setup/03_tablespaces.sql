-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/03_tablespaces.sql
-- Purpose : Task 3: data, index and temporary tablespaces; defaults and quotas. Run as SYSDBA.
-- =====================================================================
@@00_config.sql
WHENEVER SQLERROR EXIT SQL.SQLCODE
ALTER SESSION SET CONTAINER = &&pdb_name;

-- Datafile names without a path are created in the PDB's default location.
-- If your database does not use Oracle Managed Files, the statements below
-- place the files next to the PDB's SYSTEM datafile.
COLUMN dir NEW_VALUE pdb_dir NOPRINT
SELECT SUBSTR(file_name, 1, REGEXP_INSTR(file_name, '[/\][^/\]*$')) dir
  FROM dba_data_files WHERE tablespace_name = 'SYSTEM';

CREATE TABLESPACE runway_data
  DATAFILE '&&pdb_dir.runway_data01.dbf' SIZE 100M
  AUTOEXTEND ON NEXT 10M MAXSIZE 1G;

CREATE TABLESPACE runway_idx
  DATAFILE '&&pdb_dir.runway_idx01.dbf' SIZE 50M
  AUTOEXTEND ON NEXT 10M MAXSIZE 500M;

CREATE TEMPORARY TABLESPACE runway_temp
  TEMPFILE '&&pdb_dir.runway_temp01.dbf' SIZE 50M
  AUTOEXTEND ON NEXT 10M MAXSIZE 500M;

ALTER USER &&admin_user
  DEFAULT TABLESPACE runway_data
  TEMPORARY TABLESPACE runway_temp
  QUOTA UNLIMITED ON runway_data
  QUOTA UNLIMITED ON runway_idx;
