-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : queries/02_explain_plan_demo.sql
-- Purpose : Phase IV Task 5: execution plan for one query BEFORE and AFTER adding an index.
-- =====================================================================
SET LINESIZE 200 PAGESIZE 100
SPOOL tests/results/queries_02_explain_plan.txt
-- Business query: "show every departure of aircraft N324AA this week"
-- (used before assigning a gate or reconciling a delay for one aircraft).
COLUMN acid NEW_VALUE v_aircraft_id
SELECT aircraft_id acid FROM aircraft WHERE tail_number = 'N324AA';

DROP INDEX idx_flight_schedules_aircraft_id;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'FLIGHT_SCHEDULES', cascade => TRUE)

PROMPT ===== BEFORE: no index on flight_schedules.aircraft_id =====
EXPLAIN PLAN SET STATEMENT_ID = 'before' FOR
SELECT flight_id, flight_number, sched_dep_time FROM flight_schedules WHERE aircraft_id = &v_aircraft_id;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'before', 'BASIC +ROWS +COST'));

CREATE INDEX idx_flight_schedules_aircraft_id ON flight_schedules (aircraft_id) TABLESPACE runway_idx;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'FLIGHT_SCHEDULES', cascade => TRUE)

PROMPT ===== AFTER: FK index idx_flight_schedules_aircraft_id =====
EXPLAIN PLAN SET STATEMENT_ID = 'after' FOR
SELECT flight_id, flight_number, sched_dep_time FROM flight_schedules WHERE aircraft_id = &v_aircraft_id;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'after', 'BASIC +ROWS +COST'));
-- Result: TABLE ACCESS FULL (reads all 2,206 rows) becomes INDEX RANGE SCAN +
-- TABLE ACCESS BY INDEX ROWID (reads only this aircraft's few rows), lower cost.
SPOOL OFF
