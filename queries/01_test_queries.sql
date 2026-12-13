-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : queries/01_test_queries.sql
-- Purpose : Phase IV Task 10: test queries - joins, GROUP BY, subqueries and views.
-- =====================================================================
SET LINESIZE 200 PAGESIZE 100
SPOOL tests/results/queries_01_test_queries.txt

PROMPT Q1 (JOIN, 5 tables): first 10 departures on 3 July 2013 with airline, aircraft model and wake category
SELECT * FROM (
  SELECT TO_CHAR(fs.sched_dep_time, 'HH24:MI') sched, al.carrier_code || fs.flight_number flight,
         ac.tail_number, NVL(at.model_code, 'UNKNOWN') model, NVL(at.wake_category, 'M') wake,
         d.faa_code dest, fs.flight_status
    FROM flight_schedules fs
    JOIN airlines al ON al.airline_id = fs.airline_id
    JOIN airports d  ON d.airport_id  = fs.dest_airport_id
    LEFT JOIN aircraft ac       ON ac.aircraft_id = fs.aircraft_id
    LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id
   WHERE TRUNC(fs.sched_dep_time) = DATE '2013-07-03'
   ORDER BY fs.sched_dep_time)
 WHERE ROWNUM <= 10;

PROMPT Q2 (GROUP BY + HAVING): busiest scheduled hours of the week (more than 20 departures)
SELECT TO_CHAR(sched_dep_time, 'HH24') hour_of_day, COUNT(*) departures,
       ROUND(COUNT(*) / 7, 1) avg_per_day
  FROM flight_schedules
 GROUP BY TO_CHAR(sched_dep_time, 'HH24')
HAVING COUNT(*) > 20 * 7
 ORDER BY departures DESC;

PROMPT Q3 (GROUP BY on joins): flights per wake category and manufacturer
SELECT NVL(at.wake_category, 'M (default)') wake, NVL(m.manufacturer_name, 'UNKNOWN') manufacturer, COUNT(*) flights
  FROM flight_schedules fs
  LEFT JOIN aircraft ac       ON ac.aircraft_id = fs.aircraft_id
  LEFT JOIN aircraft_types at ON at.aircraft_type_id = ac.aircraft_type_id
  LEFT JOIN manufacturers m   ON m.manufacturer_id = at.manufacturer_id
 GROUP BY NVL(at.wake_category, 'M (default)'), NVL(m.manufacturer_name, 'UNKNOWN')
 ORDER BY flights DESC;

PROMPT Q4 (scalar + correlated subquery): airlines whose average delay is above the airport average
SELECT al.carrier_code, al.airline_name,
       ROUND(AVG((fs.actual_dep_time - fs.sched_dep_time) * 1440), 1) avg_delay_min
  FROM flight_schedules fs JOIN airlines al ON al.airline_id = fs.airline_id
 WHERE fs.actual_dep_time IS NOT NULL
 GROUP BY al.carrier_code, al.airline_name
HAVING AVG((fs.actual_dep_time - fs.sched_dep_time) * 1440) >
       (SELECT AVG((actual_dep_time - sched_dep_time) * 1440) FROM flight_schedules WHERE actual_dep_time IS NOT NULL)
 ORDER BY avg_delay_min DESC;

PROMPT Q5 (IN / NOT EXISTS subqueries): heavy aircraft and minutes that have more than one heavy departure scheduled
SELECT TO_CHAR(fs.sched_dep_time, 'YYYY-MM-DD HH24:MI') minute_slot, COUNT(*) heavy_departures
  FROM flight_schedules fs
 WHERE fs.aircraft_id IN (SELECT ac.aircraft_id FROM aircraft ac JOIN aircraft_types t
                            ON t.aircraft_type_id = ac.aircraft_type_id WHERE t.wake_category = 'H')
 GROUP BY TO_CHAR(fs.sched_dep_time, 'YYYY-MM-DD HH24:MI')
HAVING COUNT(*) > 1
 ORDER BY heavy_departures DESC, minute_slot FETCH FIRST 10 ROWS ONLY;

PROMPT Q6 (NOT EXISTS): gates that have never been assigned
SELECT g.gate_code, g.terminal, g.max_size_category, g.gate_status
  FROM gates g
 WHERE NOT EXISTS (SELECT 1 FROM gate_assignments ga WHERE ga.gate_id = g.gate_id)
 ORDER BY g.gate_code FETCH FIRST 10 ROWS ONLY;

PROMPT Q7-Q9: views
SELECT * FROM vw_daily_airline_summary WHERE flight_day = DATE '2013-07-04' ORDER BY flights DESC;
SELECT * FROM vw_open_runways;
SELECT * FROM vw_slot_timeline WHERE ROWNUM <= 10 ORDER BY slot_start;
SELECT * FROM vw_daily_runway_summary ORDER BY slot_day, runway_code;
SPOOL OFF
