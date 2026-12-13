-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/setup/00_config.sql
-- Purpose : Shared settings used by every setup script (edit ONLY this file).
-- =====================================================================
-- PDB name: StudentFirstName_StudentID_ProjectName_DB (no group name was assigned).
DEFINE pdb_name      = ineza_28527_runway_db
DEFINE admin_user    = ineza_admin
DEFINE em_port       = 5527
-- Passwords are NOT stored in the repository. SQL*Plus / SQLcl asks for
-- &&admin_pwd and &&pdbadm_pwd the first time they are used.
-- Lab convention (Phase III brief): admin password = your first name.
SET VERIFY OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
