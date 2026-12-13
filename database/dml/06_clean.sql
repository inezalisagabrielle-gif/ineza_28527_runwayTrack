-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/dml/06_clean.sql
-- Purpose : Phase IV Task 8: clean the staging data and record how many rows each step changed.
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200
COLUMN step_name FORMAT A70
DELETE FROM stg_cleaning_log;

DECLARE
  v_step NUMBER := 0;
  PROCEDURE log_step(p_name IN VARCHAR2, p_rows IN NUMBER) IS
  BEGIN
    v_step := v_step + 1;
    INSERT INTO stg_cleaning_log (step_no, step_name, rows_changed) VALUES (v_step, p_name, p_rows);
    DBMS_OUTPUT.PUT_LINE(RPAD(v_step || '. ' || p_name, 75) || p_rows);
  END;
BEGIN
  -- 1. Trim spaces in key text columns
  UPDATE stg_flights SET carrier = TRIM(carrier), tailnum = TRIM(tailnum), origin = TRIM(origin), dest = TRIM(dest)
   WHERE carrier <> TRIM(carrier) OR tailnum <> TRIM(tailnum) OR origin <> TRIM(origin) OR dest <> TRIM(dest);
  log_step('Trim spaces in flights carrier/tailnum/origin/dest', SQL%ROWCOUNT);
  UPDATE stg_planes SET tailnum = TRIM(tailnum), manufacturer = TRIM(manufacturer), model = TRIM(model)
   WHERE tailnum <> TRIM(tailnum) OR manufacturer <> TRIM(manufacturer) OR model <> TRIM(model);
  log_step('Trim spaces in planes tailnum/manufacturer/model', SQL%ROWCOUNT);
  UPDATE stg_airlines SET carrier = TRIM(carrier), name = TRIM(name) WHERE name <> TRIM(name) OR carrier <> TRIM(carrier);
  log_step('Trim spaces in airlines', SQL%ROWCOUNT);

  -- 2. The text "NA" means missing -> real NULL
  UPDATE stg_flights SET dep_time = NULL, dep_delay = NULL WHERE dep_time = 'NA';
  log_step('flights: dep_time/dep_delay NA -> NULL (cancelled)', SQL%ROWCOUNT);
  UPDATE stg_flights SET arr_time = NULL WHERE arr_time = 'NA';
  log_step('flights: arr_time NA -> NULL', SQL%ROWCOUNT);
  UPDATE stg_flights SET arr_delay = NULL, air_time = NULL WHERE arr_delay = 'NA';
  log_step('flights: arr_delay/air_time NA -> NULL', SQL%ROWCOUNT);
  UPDATE stg_flights SET tailnum = NULL WHERE tailnum = 'NA';
  log_step('flights: tailnum NA -> NULL', SQL%ROWCOUNT);
  UPDATE stg_planes SET year = NULL WHERE year = 'NA';
  log_step('planes: year NA -> NULL', SQL%ROWCOUNT);
  UPDATE stg_planes SET speed = NULL WHERE speed = 'NA';
  log_step('planes: speed NA -> NULL', SQL%ROWCOUNT);
  UPDATE stg_airports SET tzone = NULL WHERE tzone = 'NA';
  log_step('airports: tzone NA -> NULL', SQL%ROWCOUNT);

  -- 3. Merge manufacturer spelling variants (7 spellings -> 3 names)
  UPDATE stg_planes
     SET manufacturer = CASE
           WHEN manufacturer = 'AIRBUS INDUSTRIE'      THEN 'AIRBUS'
           WHEN manufacturer = 'CANADAIR LTD'          THEN 'CANADAIR'
           WHEN manufacturer LIKE 'MCDONNELL DOUGLAS%' THEN 'MCDONNELL DOUGLAS' END
   WHERE manufacturer IN ('AIRBUS INDUSTRIE', 'CANADAIR LTD')
      OR (manufacturer LIKE 'MCDONNELL DOUGLAS%' AND manufacturer <> 'MCDONNELL DOUGLAS');
  log_step('planes: merge manufacturer spelling variants', SQL%ROWCOUNT);

  -- 4. Remove duplicates (exact business key: carrier+flight+date+sched time)
  DELETE FROM stg_flights
   WHERE ROWID NOT IN (SELECT MIN(ROWID) FROM stg_flights
                        GROUP BY carrier, flight, year, month, day, sched_dep_time);
  log_step('flights: delete duplicate business keys', SQL%ROWCOUNT);
  DELETE FROM stg_planes WHERE ROWID NOT IN (SELECT MIN(ROWID) FROM stg_planes GROUP BY tailnum);
  log_step('planes: delete duplicate tail numbers', SQL%ROWCOUNT);

  -- 5. Destinations missing from airports.csv: add them (names from FAA)
  INSERT INTO stg_airports (faa, name, dst)
  SELECT d.faa, d.name, 'U' FROM (
    SELECT 'BQN' faa, 'Rafael Hernandez Airport' name FROM dual UNION ALL
    SELECT 'SJU', 'Luis Munoz Marin Intl' FROM dual UNION ALL
    SELECT 'STT', 'Cyril E King Airport'  FROM dual UNION ALL
    SELECT 'PSE', 'Mercedita Airport'     FROM dual) d
   WHERE NOT EXISTS (SELECT 1 FROM stg_airports a WHERE a.faa = d.faa);
  log_step('airports: add 4 destinations missing from source', SQL%ROWCOUNT);
  COMMIT;
END;
/

-- 6. Type conversion: add typed columns and fill them (kept in staging so the
--    conversion can be checked before loading).
ALTER TABLE stg_flights ADD (
  sched_dep_dt DATE, actual_dep_dt DATE, sched_arr_dt DATE, actual_arr_dt DATE,
  flight_no NUMBER(5), distance_no NUMBER(5), air_time_no NUMBER(4), in_scope CHAR(1) DEFAULT 'N');
ALTER TABLE stg_planes ADD (
  year_no NUMBER(4), engines_no NUMBER(1), seats_no NUMBER(4), speed_no NUMBER(4),
  wake_cat CHAR(1), size_cat CHAR(1));

DECLARE
  v_step NUMBER;
  PROCEDURE log_step(p_name IN VARCHAR2, p_rows IN NUMBER) IS
  BEGIN
    SELECT NVL(MAX(step_no), 0) + 1 INTO v_step FROM stg_cleaning_log;
    INSERT INTO stg_cleaning_log (step_no, step_name, rows_changed) VALUES (v_step, p_name, p_rows);
    DBMS_OUTPUT.PUT_LINE(RPAD(v_step || '. ' || p_name, 75) || p_rows);
  END;
BEGIN
  -- hhmm text -> DATE. "2400" and overnight flights are handled by adding the
  -- delay in minutes to the scheduled time instead of reading dep_time.
  UPDATE stg_flights
     SET sched_dep_dt = TO_DATE(year || '-' || month || '-' || day, 'YYYY-MM-DD')
                        + TRUNC(TO_NUMBER(sched_dep_time) / 100) / 24
                        + MOD(TO_NUMBER(sched_dep_time), 100) / 1440,
         flight_no    = TO_NUMBER(flight),
         distance_no  = TO_NUMBER(distance),
         air_time_no  = TO_NUMBER(air_time);
  log_step('flights: text -> DATE/NUMBER (sched_dep, flight, distance, air_time)', SQL%ROWCOUNT);

  UPDATE stg_flights
     SET actual_dep_dt = sched_dep_dt + TO_NUMBER(dep_delay) / 1440
   WHERE dep_delay IS NOT NULL;
  log_step('flights: actual departure = scheduled + dep_delay', SQL%ROWCOUNT);

  UPDATE stg_flights
     SET sched_arr_dt = TO_DATE(year || '-' || month || '-' || day, 'YYYY-MM-DD')
                        + TRUNC(TO_NUMBER(sched_arr_time) / 100) / 24
                        + MOD(TO_NUMBER(sched_arr_time), 100) / 1440;
  log_step('flights: text -> DATE (scheduled arrival)', SQL%ROWCOUNT);

  UPDATE stg_flights SET sched_arr_dt = sched_arr_dt + 1 WHERE sched_arr_dt <= sched_dep_dt;
  log_step('flights: overnight scheduled arrival -> +1 day', SQL%ROWCOUNT);

  UPDATE stg_flights SET actual_arr_dt = sched_arr_dt + TO_NUMBER(arr_delay) / 1440
   WHERE arr_delay IS NOT NULL;
  log_step('flights: actual arrival = scheduled arrival + arr_delay', SQL%ROWCOUNT);

  -- scope of the 3NF tables: JFK departures 1-7 July 2013
  UPDATE stg_flights SET in_scope = 'Y'
   WHERE origin = 'JFK' AND sched_dep_dt >= DATE '2013-07-01' AND sched_dep_dt < DATE '2013-07-08';
  log_step('flights: mark JFK 1-7 July 2013 as in scope', SQL%ROWCOUNT);

  UPDATE stg_planes
     SET year_no = TO_NUMBER(year), engines_no = TO_NUMBER(engines),
         seats_no = TO_NUMBER(seats), speed_no = TO_NUMBER(speed);
  log_step('planes: text -> NUMBER (year, engines, seats, speed)', SQL%ROWCOUNT);

  -- Wake category from the model family (seat counts are unreliable, e.g. ERJ 190 = 20)
  UPDATE stg_planes
     SET wake_cat = CASE
           WHEN REGEXP_LIKE(model, '^(747|767|777|787|A330|A340|A350|A380|DC-10|MD-11|L-1011)') THEN 'H'
           WHEN type = 'Fixed wing multi engine' AND seats_no >= 20 THEN 'M'
           ELSE 'L' END;
  log_step('planes: derive wake category H/M/L', SQL%ROWCOUNT);

  UPDATE stg_planes
     SET size_cat = CASE WHEN wake_cat = 'H' OR seats_no >= 200 THEN 'L'
                         WHEN seats_no >= 100 THEN 'M' ELSE 'S' END;
  log_step('planes: derive gate size category S/M/L', SQL%ROWCOUNT);
  COMMIT;
END;
/

PROMPT Conversion checks (all should be 0):
SELECT COUNT(*) bad_sched_dep FROM stg_flights WHERE sched_dep_dt IS NULL;
SELECT COUNT(*) dep_time_mismatch FROM stg_flights
 WHERE dep_time IS NOT NULL
   AND MOD(TO_NUMBER(dep_time), 2400) <> TO_NUMBER(TO_CHAR(actual_dep_dt, 'HH24MI'));

COLUMN step_name FORMAT A70
SELECT step_no, step_name, rows_changed FROM stg_cleaning_log ORDER BY step_no;
