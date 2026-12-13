-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/ddl/04_views.sql
-- Purpose : Phase IV Task 6: reporting, summary and protected views.
-- =====================================================================
-- 1) REPORTING VIEW: the runway timeline in one readable row per slot
CREATE OR REPLACE VIEW vw_slot_timeline AS
SELECT rs.slot_id,
       rw.runway_code,
       rs.slot_start,
       rs.slot_end,
       al.carrier_code || fs.flight_number           AS flight,
       al.airline_name,
       ac.tail_number,
       NVL(at.model_code, 'UNKNOWN')                 AS aircraft_model,
       NVL(at.wake_category, 'M')                    AS wake_category,
       dst.faa_code                                  AS destination,
       fs.sched_dep_time,
       ROUND((rs.slot_start - fs.sched_dep_time) * 1440) AS slot_shift_min,
       rs.override_flag,
       rs.slot_status,
       sr.request_id
  FROM runway_slots rs
  JOIN slot_requests    sr  ON sr.request_id = rs.request_id
  JOIN flight_schedules fs  ON fs.flight_id  = sr.flight_id
  JOIN airlines         al  ON al.airline_id = fs.airline_id
  JOIN runways          rw  ON rw.runway_id  = rs.runway_id
  JOIN airports         dst ON dst.airport_id = fs.dest_airport_id
  LEFT JOIN aircraft       ac ON ac.aircraft_id = fs.aircraft_id
  LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id;

-- 2) SUMMARY VIEW: departures per day and airline with delay statistics
CREATE OR REPLACE VIEW vw_daily_airline_summary AS
SELECT TRUNC(fs.sched_dep_time)                              AS flight_day,
       al.carrier_code,
       al.airline_name,
       COUNT(*)                                              AS flights,
       SUM(CASE WHEN fs.flight_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled,
       ROUND(AVG((fs.actual_dep_time - fs.sched_dep_time) * 1440), 1)  AS avg_dep_delay_min,
       MAX(ROUND((fs.actual_dep_time - fs.sched_dep_time) * 1440))     AS max_dep_delay_min
  FROM flight_schedules fs
  JOIN airlines al ON al.airline_id = fs.airline_id
 GROUP BY TRUNC(fs.sched_dep_time), al.carrier_code, al.airline_name;

-- 3) SUMMARY VIEW: runway use per day (used by the dashboard)
CREATE OR REPLACE VIEW vw_daily_runway_summary AS
SELECT TRUNC(rs.slot_start) AS slot_day,
       rw.runway_code,
       COUNT(*)             AS slots,
       SUM(CASE WHEN rs.override_flag = 'Y' THEN 1 ELSE 0 END) AS overrides,
       MIN(rs.slot_start)   AS first_slot,
       MAX(rs.slot_start)   AS last_slot
  FROM runway_slots rs
  JOIN runways rw ON rw.runway_id = rs.runway_id
 WHERE rs.slot_status = 'ACTIVE'
 GROUP BY TRUNC(rs.slot_start), rw.runway_code;

-- 4) PROTECTED VIEW (WITH CHECK OPTION): controllers may edit runways through
--    this view, but only OPEN runways are visible and no row can be changed
--    into a state the view would hide (e.g. CLOSED) through it.
CREATE OR REPLACE VIEW vw_open_runways AS
SELECT runway_id, airport_id, runway_code, length_m, max_wake_category, runway_status
  FROM runways
 WHERE runway_status = 'OPEN'
  WITH CHECK OPTION CONSTRAINT ck_vw_open_runways;

-- 5) PROTECTED VIEW (WITH READ ONLY): what airline officers may see of the
--    timeline - no DML at all is possible through it.
CREATE OR REPLACE VIEW vw_airline_slot_board AS
SELECT flight, airline_name, runway_code, slot_start, slot_shift_min, slot_status
  FROM vw_slot_timeline
  WITH READ ONLY CONSTRAINT ro_vw_airline_slot_board;

-- 6) REPORTING VIEW: conflict alerts (rejected or flagged requests)
CREATE OR REPLACE VIEW vw_conflict_alerts AS
SELECT sr.request_id, al.carrier_code || fs.flight_number AS flight,
       sr.requested_time, sr.request_status, sr.reject_reason, sr.decided_at
  FROM slot_requests sr
  JOIN flight_schedules fs ON fs.flight_id = sr.flight_id
  JOIN airlines al ON al.airline_id = fs.airline_id
 WHERE sr.request_status IN ('REJECTED', 'FLAGGED');

SELECT view_name, read_only FROM user_views ORDER BY view_name;
