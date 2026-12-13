-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/tests/10_validation.sql
-- Purpose : Phase IV Task 10: row counts staging vs tables, orphan checks, constraint status.
-- =====================================================================
SET LINESIZE 200 PAGESIZE 200
SPOOL tests/results/10_validation.txt
SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb, TO_CHAR(SYSDATE,'YYYY-MM-DD HH24:MI') run_at FROM dual;

PROMPT 1) Row counts: staging vs 3NF tables
SELECT 'airlines' entity, (SELECT COUNT(*) FROM stg_airlines) staging_rows, (SELECT COUNT(*) FROM airlines) table_rows,
       'all loaded' explanation FROM dual UNION ALL
SELECT 'airports', (SELECT COUNT(*) FROM stg_airports), (SELECT COUNT(*) FROM airports),
       '1458 raw + 4 added destinations' FROM dual UNION ALL
SELECT 'aircraft', (SELECT COUNT(*) FROM stg_planes), (SELECT COUNT(*) FROM aircraft), 'all loaded' FROM dual UNION ALL
SELECT 'aircraft types', (SELECT COUNT(DISTINCT manufacturer || '|' || model) FROM stg_planes),
       (SELECT COUNT(*) FROM aircraft_types), 'one row per manufacturer+model' FROM dual UNION ALL
SELECT 'flights (JFK 1-7 Jul)', (SELECT COUNT(*) FROM stg_flights WHERE in_scope = 'Y'),
       (SELECT COUNT(*) FROM flight_schedules), 'subset chosen for the model airport' FROM dual UNION ALL
SELECT 'slot requests', (SELECT COUNT(*) FROM stg_flights WHERE in_scope = 'Y' AND actual_dep_dt IS NOT NULL AND sched_dep_dt < DATE '2013-07-07'),
       (SELECT COUNT(*) FROM slot_requests), 'one per non-cancelled flight 1-6 Jul (7 Jul kept for the app demo)' FROM dual;

PROMPT 2) Orphan checks (every count must be 0)
SELECT 'flight without airline' chk, COUNT(*) orphans FROM flight_schedules f
 WHERE NOT EXISTS (SELECT 1 FROM airlines a WHERE a.airline_id = f.airline_id) UNION ALL
SELECT 'flight with unknown aircraft', COUNT(*) FROM flight_schedules f
 WHERE f.aircraft_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM aircraft a WHERE a.aircraft_id = f.aircraft_id) UNION ALL
SELECT 'flight without destination', COUNT(*) FROM flight_schedules f
 WHERE NOT EXISTS (SELECT 1 FROM airports a WHERE a.airport_id = f.dest_airport_id) UNION ALL
SELECT 'aircraft without type', COUNT(*) FROM aircraft a
 WHERE NOT EXISTS (SELECT 1 FROM aircraft_types t WHERE t.aircraft_type_id = a.aircraft_type_id) UNION ALL
SELECT 'request without flight', COUNT(*) FROM slot_requests r
 WHERE NOT EXISTS (SELECT 1 FROM flight_schedules f WHERE f.flight_id = r.flight_id) UNION ALL
SELECT 'slot without request', COUNT(*) FROM runway_slots s
 WHERE NOT EXISTS (SELECT 1 FROM slot_requests r WHERE r.request_id = s.request_id) UNION ALL
SELECT 'gate assignment without gate', COUNT(*) FROM gate_assignments g
 WHERE NOT EXISTS (SELECT 1 FROM gates x WHERE x.gate_id = g.gate_id);

PROMPT 3) Constraints that are NOT enabled+validated (must return no rows)
SELECT constraint_name, table_name, status, validated FROM user_constraints
 WHERE (status <> 'ENABLED' OR validated <> 'VALIDATED') AND table_name NOT LIKE 'BIN$%'
-- view READ ONLY / CHECK OPTION constraints (types O, V) are never 'validated' by design
   AND constraint_type NOT IN ('O', 'V');

PROMPT 4) Flights whose tail number was unknown (aircraft_id NULL, defaults to MEDIUM wake)
SELECT COUNT(*) flights_without_aircraft FROM flight_schedules WHERE aircraft_id IS NULL;
SPOOL OFF
