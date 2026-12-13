-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/04_archive_log.sql
-- Purpose : Task 4: show and (local install only) enable ARCHIVELOG mode. Run as SYSDBA in CDB$ROOT.
-- =====================================================================
@@00_config.sql
ALTER SESSION SET CONTAINER = CDB$ROOT;

-- WHY ARCHIVE LOGGING CANNOT BE ENABLED FOR ONE PDB:
--   All PDBs in a container database share ONE set of online redo logs and
--   ONE control file, both owned by the CDB. ARCHIVELOG mode decides what
--   happens to those shared redo logs when they fill up, so it can only be
--   switched for the whole CDB (as SYSDBA, with the CDB mounted, not open).
--   Every PDB in the CDB is therefore in the same archive log mode.

SELECT name, log_mode FROM v$database;
ARCHIVE LOG LIST

-- ---------------------------------------------------------------------
-- LOCAL INSTALLATION ONLY. NEVER run this block on the shared lab server.
-- It restarts the whole CDB. Remove the leading "--" to run it.
-- ---------------------------------------------------------------------
-- SHUTDOWN IMMEDIATE
-- STARTUP MOUNT
-- ALTER DATABASE ARCHIVELOG;
-- ALTER DATABASE OPEN;
-- ALTER PLUGGABLE DATABASE ALL OPEN;      -- saved state also reopens it
-- SELECT name, log_mode FROM v$database;  -- expect ARCHIVELOG
-- ARCHIVE LOG LIST
