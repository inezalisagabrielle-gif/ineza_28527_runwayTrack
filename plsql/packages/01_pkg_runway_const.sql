-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/packages/01_pkg_runway_const.sql
-- Purpose : Constants, error codes and named exceptions shared by all PL/SQL code (no hard-coded values elsewhere).
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_runway_const AS
  -- Business settings that may change: edit here, never inside the code
  c_slot_minutes      CONSTANT PLS_INTEGER := 1;    -- runway occupancy of one movement
  c_default_wake      CONSTANT CHAR(1)     := 'M';  -- used when the aircraft type is unknown
  c_auto_shift_min    CONSTANT PLS_INTEGER := 15;   -- system may move a slot up to 15 min alone
  c_max_shift_min     CONSTANT PLS_INTEGER := 120;  -- a controller may accept up to 120 min
  c_gate_before_min   CONSTANT PLS_INTEGER := 45;   -- gate occupied 45 min before departure
  c_gate_after_min    CONSTANT PLS_INTEGER := 15;   -- ... and 15 min after
  c_delay_tolerance   CONSTANT PLS_INTEGER := 15;   -- actual vs slot difference that counts as delay
  c_batch_size        CONSTANT PLS_INTEGER := 100;  -- rows per BULK COLLECT fetch / commit
  c_wake_order        CONSTANT VARCHAR2(3) := 'LMH';-- LIGHT < MEDIUM < HEAVY
  c_size_order        CONSTANT VARCHAR2(3) := 'SML';-- SMALL < MEDIUM < LARGE

  -- Error numbers (user-defined range -20000 .. -20999)
  c_err_slot_conflict   CONSTANT PLS_INTEGER := -20101;
  c_err_separation      CONSTANT PLS_INTEGER := -20102;
  c_err_runway_unusable CONSTANT PLS_INTEGER := -20103;
  c_err_not_found       CONSTANT PLS_INTEGER := -20104;
  c_err_invalid_input   CONSTANT PLS_INTEGER := -20105;
  c_err_no_slot         CONSTANT PLS_INTEGER := -20106;
  c_err_no_gate         CONSTANT PLS_INTEGER := -20107;
  c_err_unexpected      CONSTANT PLS_INTEGER := -20199;

  -- Named exceptions (EXCEPTION_INIT needs a literal number)
  e_slot_conflict         EXCEPTION; PRAGMA EXCEPTION_INIT(e_slot_conflict,         -20101);
  e_insufficient_separation EXCEPTION; PRAGMA EXCEPTION_INIT(e_insufficient_separation, -20102);
  e_runway_unusable       EXCEPTION; PRAGMA EXCEPTION_INIT(e_runway_unusable,       -20103);
  e_not_found             EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_found,             -20104);
  e_invalid_input         EXCEPTION; PRAGMA EXCEPTION_INIT(e_invalid_input,         -20105);
END pkg_runway_const;
/
SHOW ERRORS
