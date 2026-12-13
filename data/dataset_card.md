# Dataset Card — nycflights13 (airport operations data)

**Project:** Kigali Smart Airport — Runway Slot Scheduling and Conflict Prevention System
**Student:** INEZA Lisa Gabrielle · 28527 · INSY 8311

## 1. Source

| Item | Value |
|---|---|
| Name | `nycflights13` — on-time data for all flights that departed New York City (EWR, JFK, LGA) in 2013 |
| Original publisher | US Bureau of Transportation Statistics (BTS) and FAA aircraft registry, packaged by H. Wickham |
| Download link | https://pypi.org/project/nycflights13/ (Python package v0.0.3, mirrors the R package https://github.com/tidyverse/nycflights13) |
| Licence | **CC0 1.0** (public domain). The underlying BTS/FAA data is US-government public data |
| Format | CSV, comma-separated, UTF-8, header row, missing values written as the text `NA` |
| Date collected | 2026-12-13 |
| Files kept in `data/raw/` | `flights.csv`, `planes.csv`, `airlines.csv`, `airports.csv` |
| File dropped | `weather.csv` (hourly weather; not needed for runway slot scheduling) |

### Why this dataset (change from Phase 0)
Phase 0 named a Kaggle flights dataset. Kaggle requires an account login to download, so the
project uses `nycflights13`, which has the same kind of data (flight numbers, carriers, aircraft
tail numbers and models, origin/destination, scheduled and actual times) and is openly licensed.
It also has a separate aircraft file (`planes.csv`) with model, seats and engines, which the
project needs to derive the **wake-turbulence category** of each aircraft.

The data is from New York, not Kigali. JFK (4 runways, very busy) is used as the model airport:
the same slot and separation rules apply to Kigali International Airport.

## 2. Size and what one record represents

| File | Records (excluding header) | Columns | One record represents | SHA-256 (first 12) |
|---|---:|---:|---|---|
| `flights.csv` | **336,776** | 19 | One scheduled departure from a NYC airport on one day | `563db8f117fa` |
| `planes.csv` | 3,322 | 9 | One aircraft (tail number) with its model | `21cdcb4effe6` |
| `airlines.csv` | 16 | 2 | One airline (carrier code and name) | `162551bd3401` |
| `airports.csv` | 1,458 | 8 | One airport (FAA code, name, location, time zone) | `36c290b69800` |

### Columns
- **flights.csv**: `year, month, day, dep_time, sched_dep_time, dep_delay, arr_time, sched_arr_time, arr_delay, carrier, flight, tailnum, origin, dest, air_time, distance, hour, minute, time_hour`
- **planes.csv**: `tailnum, year, type, manufacturer, model, engines, seats, speed, engine`
- **airlines.csv**: `carrier, name`
- **airports.csv**: `faa, name, lat, lon, alt, tz, dst, tzone`

## 3. Personal data and anonymisation
The dataset holds no passenger or crew data. However, `planes.csv → manufacturer` contains the
names of **10 private individuals** who home-built their aircraft (11 rows). These names were
replaced with `PRIVATE BUILDER 01` … `PRIVATE BUILDER 10` before the file was stored.
This is the **only** change made to the downloaded files; all other bytes are exactly as downloaded.

## 4. Quality report (counted, not fixed — fixing happens in Phase IV)

Counts were produced with a pandas script reading every column as text.

### flights.csv (336,776 rows)
| # | Issue | Count | Phase IV action |
|---|---|---:|---|
| F1 | Exact duplicate rows | 0 | none needed |
| F2 | Duplicate business key (carrier + flight + date + sched_dep_time) | 0 | UNIQUE constraint protects it |
| F3 | `dep_time` = `NA` (flight cancelled) | 8,255 | status `CANCELLED`, actual time NULL |
| F4 | `dep_delay` = `NA` | 8,255 | NULL |
| F5 | `arr_time` = `NA` | 8,713 | NULL |
| F6 | `arr_delay` / `air_time` = `NA` (diverted or cancelled) | 9,430 | NULL |
| F7 | `tailnum` = `NA` (no aircraft recorded) | 2,512 | `aircraft_id` NULL |
| F8 | `tailnum` not found in planes.csv | 50,094 rows (721 tail numbers) | `aircraft_id` NULL, wake category defaults to MEDIUM |
| F9 | `dest` not found in airports.csv (BQN, SJU, STT, PSE) | 7,602 | add the 4 airports as reference rows |
| F10 | Times stored as integer text `hhmm` (e.g. `517` = 05:17) | all 4 time columns | convert with date parts to DATE |
| F11 | `dep_time` = `2400` (midnight written as 24:00) | 29 | convert to 00:00 next day |
| F12 | `arr_time` = `2400` | 150 | convert to 00:00 next day |
| F13 | Overnight flights: actual `arr_time` < `dep_time` | 10,633 (6,078 already overnight in the *scheduled* times) | add one day to the arrival date |
| F14 | Date split across 3 text columns (`year`, `month`, `day`) | all rows | combine to DATE |
| F15 | `time_hour` is an ISO-8601 UTC text, redundant with date + hour | all rows | dropped (derivable) |
| F16 | Numbers stored as text (`distance`, `air_time`, delays) | all rows | TO_NUMBER |

### planes.csv (3,322 rows)
| # | Issue | Count | Phase IV action |
|---|---|---:|---|
| P1 | Duplicate tail numbers | 0 | UNIQUE constraint |
| P2 | `year` = `NA` | 70 | NULL `year_built` |
| P3 | `speed` = `NA` | 3,299 (99.3 %) | kept as nullable `cruise_speed` |
| P4 | Spelling variants of the same manufacturer | 3 manufacturers written 7 ways: `AIRBUS` / `AIRBUS INDUSTRIE`; `CANADAIR` / `CANADAIR LTD`; `MCDONNELL DOUGLAS` / `MCDONNELL DOUGLAS AIRCRAFT CO` / `MCDONNELL DOUGLAS CORPORATION` | merge to one name each (518 rows changed in Phase IV) |
| P5 | Same model with two different `engine` values | 2 models | keep the most frequent value |
| P6 | Implausible seat count (e.g. Embraer ERJ 190 listed with 20 seats; real value ≈ 100) | at least 1 model | wake category derived from model family, not seats |
| P7 | Non-airline aircraft (rotorcraft, single-engine) | 30 | kept; categorised LIGHT |

### airlines.csv (16 rows) and airports.csv (1,458 rows)
| # | Issue | Count | Phase IV action |
|---|---|---:|---|
| A1 | Duplicates / missing values in airlines | 0 | none |
| A2 | `tzone` = `NA` in airports | 3 | NULL |
| A3 | `dst` = `U` (unknown daylight-saving rule) | 47 | keep `U`; CHECK allows A/U/N |
| A4 | Lat/lon/alt stored as text | all rows | TO_NUMBER |

## 5. Subset used in the database
The database models one airport. Phase IV loads **all 336,776 rows into staging**, then moves
into the 3NF tables the **JFK departures of 1–7 July 2013 (2,206 flights)**, together with all
16 airlines, all airports, and all aircraft and aircraft types. The week has 935 flights that
share a scheduled minute with another flight on the same day, which is exactly the conflict the
system must resolve.
