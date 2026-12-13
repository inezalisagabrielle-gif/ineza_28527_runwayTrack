-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/dml/07_load_tables.sql
-- Purpose : Phase IV Task 9: move clean staging data into the 3NF tables, parents first, plus reference data for runways, gates, users and wake rules.
-- =====================================================================
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT ROLLBACK

-- ---------- 1. Parents from the raw data -----------------------------
INSERT INTO manufacturers (manufacturer_name)
SELECT DISTINCT manufacturer FROM stg_planes WHERE manufacturer IS NOT NULL;

INSERT INTO airlines (carrier_code, airline_name)
SELECT carrier, name FROM stg_airlines;

INSERT INTO airports (faa_code, airport_name, latitude, longitude, altitude_ft, utc_offset, dst_flag, time_zone)
SELECT faa, name, TO_NUMBER(lat), TO_NUMBER(lon), TO_NUMBER(alt), TO_NUMBER(tz), NVL(dst, 'U'), tzone
  FROM stg_airports;

-- one row per (manufacturer, model); engine type = most frequent value (P5)
INSERT INTO aircraft_types (manufacturer_id, model_code, aircraft_class, engine_count, engine_type,
                            seat_count, cruise_speed, wake_category, size_category)
SELECT m.manufacturer_id, p.model, MAX(p.type), MAX(p.engines_no), STATS_MODE(p.engine),
       MAX(p.seats_no), MAX(p.speed_no), MAX(p.wake_cat), MAX(p.size_cat)
  FROM stg_planes p
  JOIN manufacturers m ON m.manufacturer_name = p.manufacturer
 GROUP BY m.manufacturer_id, p.model;

INSERT INTO aircraft (tail_number, aircraft_type_id, year_built)
SELECT p.tailnum, t.aircraft_type_id, p.year_no
  FROM stg_planes p
  JOIN manufacturers  m ON m.manufacturer_name = p.manufacturer
  JOIN aircraft_types t ON t.manufacturer_id = m.manufacturer_id AND t.model_code = p.model;

-- ---------- 2. Reference data for the runway process ----------------
-- JFK runways (real lengths). 04R/22L is too short for HEAVY aircraft.
INSERT INTO runways (airport_id, runway_code, length_m, max_wake_category, runway_status)
SELECT a.airport_id, r.code, r.len, r.wake, r.status
  FROM airports a,
       (SELECT '04L/22R' code, 3682 len, 'H' wake, 'OPEN' status FROM dual UNION ALL
        SELECT '04R/22L',      2560,     'M',      'OPEN'        FROM dual UNION ALL
        SELECT '13R/31L',      4423,     'H',      'OPEN'        FROM dual UNION ALL
        SELECT '13L/31R',      3048,     'H',      'MAINTENANCE' FROM dual) r
 WHERE a.faa_code = 'JFK';

-- 40 gates in terminals T1, T4, T5, T8; every 4th gate takes large aircraft
INSERT INTO gates (airport_id, gate_code, terminal, max_size_category, gate_status)
SELECT a.airport_id,
       t.term || '-' || LPAD(g.n, 2, '0'),
       t.term,
       CASE WHEN MOD(g.n, 4) = 0 THEN 'L' WHEN MOD(g.n, 2) = 0 THEN 'M' ELSE 'S' END,
       CASE WHEN t.term = 'T8' AND g.n = 10 THEN 'MAINTENANCE' ELSE 'AVAILABLE' END
  FROM airports a,
       (SELECT 'T1' term FROM dual UNION ALL SELECT 'T4' FROM dual UNION ALL
        SELECT 'T5' FROM dual UNION ALL SELECT 'T8' FROM dual) t,
       (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 10) g
 WHERE a.faa_code = 'JFK';

-- Role accounts only (no real people): one operations officer per airline
INSERT INTO system_users (username, full_name, user_role, airline_id)
SELECT 'ops_' || LOWER(carrier_code), airline_name || ' Operations Officer', 'AIRLINE_OFFICER', airline_id
  FROM airlines;
INSERT INTO system_users (username, full_name, user_role) VALUES ('atc_01', 'Air Traffic Controller 01', 'ATC');
INSERT INTO system_users (username, full_name, user_role) VALUES ('atc_02', 'Air Traffic Controller 02', 'ATC');
INSERT INTO system_users (username, full_name, user_role) VALUES ('mgr_01', 'Airport Operations Manager 01', 'MANAGER');
INSERT INTO system_users (username, full_name, user_role) VALUES ('system', 'Runway Management System', 'SYSTEM');

-- Minimum minutes between a LEADING and a FOLLOWING departure (simplified ICAO)
INSERT INTO wake_separation_rules (leader_category, follower_category, min_separation_min)
SELECT l, f, m FROM (
  SELECT 'H' l, 'H' f, 2 m FROM dual UNION ALL SELECT 'H', 'M', 2 FROM dual UNION ALL
  SELECT 'H', 'L', 3 FROM dual UNION ALL       SELECT 'M', 'H', 1 FROM dual UNION ALL
  SELECT 'M', 'M', 1 FROM dual UNION ALL       SELECT 'M', 'L', 2 FROM dual UNION ALL
  SELECT 'L', 'H', 1 FROM dual UNION ALL       SELECT 'L', 'M', 1 FROM dual UNION ALL
  SELECT 'L', 'L', 1 FROM dual);

-- ---------- 3. Child: flight schedules (JFK, 1-7 July 2013) ---------
INSERT INTO flight_schedules (airline_id, flight_number, aircraft_id, origin_airport_id, dest_airport_id,
                              operation_type, sched_dep_time, actual_dep_time, sched_arr_time,
                              actual_arr_time, air_time_min, distance_mi, flight_status)
SELECT al.airline_id, s.flight_no, ac.aircraft_id, o.airport_id, d.airport_id,
       'DEP', s.sched_dep_dt, s.actual_dep_dt, s.sched_arr_dt, s.actual_arr_dt,
       s.air_time_no, s.distance_no,
       CASE WHEN s.actual_dep_dt IS NULL THEN 'CANCELLED'
            WHEN s.actual_dep_dt > s.sched_dep_dt + 15/1440 THEN 'DELAYED'
            ELSE 'DEPARTED' END
  FROM stg_flights s
  JOIN airlines al ON al.carrier_code = s.carrier
  JOIN airports o  ON o.faa_code = s.origin
  JOIN airports d  ON d.faa_code = s.dest
  LEFT JOIN aircraft ac ON ac.tail_number = s.tailnum
 WHERE s.in_scope = 'Y';

-- ---------- 4. Child: one PENDING slot request per non-cancelled flight of 1-6 July
--               (submitted by the airline's operations officer). Phase V
--               allocates runway slots for them. 7 July is left for live
--               requests in the app demo.
INSERT INTO slot_requests (flight_id, runway_id, requested_by, requested_time, request_status, created_at)
SELECT fs.flight_id, NULL, u.user_id, fs.sched_dep_time, 'PENDING',
       CAST(fs.sched_dep_time - 1 AS TIMESTAMP)
  FROM flight_schedules fs
  JOIN system_users u ON u.airline_id = fs.airline_id AND u.user_role = 'AIRLINE_OFFICER'
 WHERE fs.flight_status <> 'CANCELLED'
   AND fs.sched_dep_time < DATE '2013-07-07';

COMMIT;

SELECT 'MANUFACTURERS' tbl, COUNT(*) n FROM manufacturers UNION ALL
SELECT 'AIRLINES', COUNT(*) FROM airlines UNION ALL
SELECT 'AIRPORTS', COUNT(*) FROM airports UNION ALL
SELECT 'AIRCRAFT_TYPES', COUNT(*) FROM aircraft_types UNION ALL
SELECT 'AIRCRAFT', COUNT(*) FROM aircraft UNION ALL
SELECT 'RUNWAYS', COUNT(*) FROM runways UNION ALL
SELECT 'GATES', COUNT(*) FROM gates UNION ALL
SELECT 'SYSTEM_USERS', COUNT(*) FROM system_users UNION ALL
SELECT 'WAKE_SEPARATION_RULES', COUNT(*) FROM wake_separation_rules UNION ALL
SELECT 'FLIGHT_SCHEDULES', COUNT(*) FROM flight_schedules UNION ALL
SELECT 'SLOT_REQUESTS', COUNT(*) FROM slot_requests;
WHENEVER SQLERROR CONTINUE
