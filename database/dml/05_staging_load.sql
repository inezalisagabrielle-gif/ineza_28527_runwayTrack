-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/dml/05_staging_load.sql
-- Purpose : Phase IV Task 7: load the raw CSV files into all-text staging tables through external tables.
-- =====================================================================
-- HOW: an external table reads a CSV file directly from a folder on the
-- DATABASE SERVER. Copy data/raw/*.csv there and enter that folder's path.
--   Local Windows install : C:\capstone\data\raw
--   Docker container      : /opt/oracle/raw
-- Alternative: SQL Developer > right-click a STG_ table > Import Data, keep
-- every column VARCHAR2, and skip the external-table part of this script.
SET SERVEROUTPUT ON
CREATE OR REPLACE DIRECTORY runway_raw_dir AS '&raw_dir_path';

-- ---------- external tables: read-only windows on the CSV files --------
CREATE TABLE ext_flights (
  year VARCHAR2(10), month VARCHAR2(10), day VARCHAR2(10),
  dep_time VARCHAR2(10), sched_dep_time VARCHAR2(10), dep_delay VARCHAR2(10),
  arr_time VARCHAR2(10), sched_arr_time VARCHAR2(10), arr_delay VARCHAR2(10),
  carrier VARCHAR2(10), flight VARCHAR2(10), tailnum VARCHAR2(20),
  origin VARCHAR2(10), dest VARCHAR2(10), air_time VARCHAR2(10),
  distance VARCHAR2(10), hour VARCHAR2(10), minute VARCHAR2(10), time_hour VARCHAR2(30))
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY runway_raw_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL)
  LOCATION ('flights.csv'))
REJECT LIMIT UNLIMITED;

CREATE TABLE ext_planes (
  tailnum VARCHAR2(20), year VARCHAR2(10), type VARCHAR2(60), manufacturer VARCHAR2(60),
  model VARCHAR2(60), engines VARCHAR2(10), seats VARCHAR2(10), speed VARCHAR2(10), engine VARCHAR2(30))
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY runway_raw_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL)
  LOCATION ('planes.csv'))
REJECT LIMIT UNLIMITED;

CREATE TABLE ext_airlines (carrier VARCHAR2(10), name VARCHAR2(100))
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY runway_raw_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL)
  LOCATION ('airlines.csv'))
REJECT LIMIT UNLIMITED;

CREATE TABLE ext_airports (
  faa VARCHAR2(10), name VARCHAR2(120), lat VARCHAR2(30), lon VARCHAR2(30), alt VARCHAR2(20),
  tz VARCHAR2(10), dst VARCHAR2(5), tzone VARCHAR2(60))
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY runway_raw_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL)
  LOCATION ('airports.csv'))
REJECT LIMIT UNLIMITED;

-- ---------- staging tables: same text columns + a load timestamp --------
CREATE TABLE stg_flights  TABLESPACE runway_data AS SELECT e.*, SYSTIMESTAMP loaded_at FROM ext_flights  e;
CREATE TABLE stg_planes   TABLESPACE runway_data AS SELECT e.*, SYSTIMESTAMP loaded_at FROM ext_planes   e;
CREATE TABLE stg_airlines TABLESPACE runway_data AS SELECT e.*, SYSTIMESTAMP loaded_at FROM ext_airlines e;
CREATE TABLE stg_airports TABLESPACE runway_data AS SELECT e.*, SYSTIMESTAMP loaded_at FROM ext_airports e;

-- ---------- log of every cleaning step (filled by 06_clean.sql) --------
CREATE TABLE stg_cleaning_log (
  step_no      NUMBER(3)     CONSTRAINT pk_stg_cleaning_log PRIMARY KEY,
  step_name    VARCHAR2(120) CONSTRAINT nn_stg_cleaning_log_step_name NOT NULL,
  rows_changed NUMBER        CONSTRAINT nn_stg_cleaning_log_rows NOT NULL,
  run_at       TIMESTAMP     DEFAULT SYSTIMESTAMP
) TABLESPACE runway_data;

-- Expected: flights 336776, planes 3322, airlines 16, airports 1458
SELECT 'STG_FLIGHTS' stg_table, COUNT(*) row_count FROM stg_flights  UNION ALL
SELECT 'STG_PLANES',            COUNT(*)           FROM stg_planes   UNION ALL
SELECT 'STG_AIRLINES',          COUNT(*)           FROM stg_airlines UNION ALL
SELECT 'STG_AIRPORTS',          COUNT(*)           FROM stg_airports;
