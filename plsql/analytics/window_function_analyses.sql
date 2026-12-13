-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/analytics/window_function_analyses.sql
-- Purpose : Phase V: window-function analyses, each with the business question it answers.
-- =====================================================================
SET LINESIZE 200 PAGESIZE 100
SPOOL tests/results/phase5_analytics.txt

PROMPT A1 RANK - Which airlines use the runway most each day? (who to involve first in peak-hour talks)
SELECT * FROM (
  SELECT TRUNC(fs.sched_dep_time) day, al.carrier_code, COUNT(*) departures,
         RANK() OVER (PARTITION BY TRUNC(fs.sched_dep_time) ORDER BY COUNT(*) DESC) rank_in_day
    FROM flight_schedules fs JOIN airlines al ON al.airline_id = fs.airline_id
   GROUP BY TRUNC(fs.sched_dep_time), al.carrier_code)
 WHERE rank_in_day <= 3 ORDER BY day, rank_in_day;

PROMPT A2 LAG - How much time really separates consecutive departures on each runway? (tight pairs = risk)
SELECT * FROM (
  SELECT runway_code, flight, wake_category, slot_start,
         LAG(wake_category) OVER (PARTITION BY runway_code ORDER BY slot_start) prev_wake,
         ROUND((slot_start - LAG(slot_start) OVER (PARTITION BY runway_code ORDER BY slot_start)) * 1440, 1) gap_min
    FROM vw_slot_timeline WHERE slot_status = 'ACTIVE' AND TRUNC(slot_start) = DATE '2013-07-03')
 WHERE gap_min IS NOT NULL ORDER BY gap_min, slot_start FETCH FIRST 15 ROWS ONLY;

PROMPT A3 Running total - How does demand build up over 3 July? (when to open the extra runway)
SELECT TO_CHAR(slot_start, 'HH24') hour, COUNT(*) slots_in_hour,
       SUM(COUNT(*)) OVER (ORDER BY TO_CHAR(slot_start, 'HH24')) running_total,
       ROUND(AVG(COUNT(*)) OVER (ORDER BY TO_CHAR(slot_start, 'HH24') ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1) moving_avg_3h
  FROM runway_slots WHERE slot_status = 'ACTIVE' AND TRUNC(slot_start) = DATE '2013-07-03'
 GROUP BY TO_CHAR(slot_start, 'HH24') ORDER BY hour;

PROMPT A4 LEAD - Which flights were pushed furthest from their requested time, and what follows them? (schedule changes to propose)
SELECT * FROM (
  SELECT flight, runway_code, sched_dep_time, slot_start, slot_shift_min,
         LEAD(flight) OVER (PARTITION BY runway_code ORDER BY slot_start) next_flight
    FROM vw_slot_timeline WHERE slot_status = 'ACTIVE')
 WHERE slot_shift_min > 0 ORDER BY slot_shift_min DESC FETCH FIRST 10 ROWS ONLY;

PROMPT A5 NTILE + share - Which airlines are in the worst delay quartile? (who needs slot-adherence warnings)
SELECT carrier_code, avg_delay_min, delay_quartile,
       ROUND(100 * RATIO_TO_REPORT(flights) OVER (), 1) pct_of_traffic
  FROM (SELECT al.carrier_code, COUNT(*) flights,
               ROUND(AVG((fs.actual_dep_time - fs.sched_dep_time) * 1440), 1) avg_delay_min,
               NTILE(4) OVER (ORDER BY AVG((fs.actual_dep_time - fs.sched_dep_time) * 1440)) delay_quartile
          FROM flight_schedules fs JOIN airlines al ON al.airline_id = fs.airline_id
         WHERE fs.actual_dep_time IS NOT NULL GROUP BY al.carrier_code)
 ORDER BY avg_delay_min DESC;
SPOOL OFF
