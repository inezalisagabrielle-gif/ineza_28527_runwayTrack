# Normalization — UNF → 1NF → 2NF → 3NF

**Project:** Kigali Smart Airport — Runway Slot Scheduling · INEZA Lisa Gabrielle · 28527

All rows below are **real rows** from `data/raw/` (JFK departures on 1 July 2013).

## UNF — the raw data seen as one nested record

When the four raw files are joined, one airline's daily schedule at JFK looks like this
(NoSQL-style). The list of flights is a **repeating group**, and every flight repeats the
aircraft, model and destination details.

```json
{ "date": "2013-07-01", "origin": "JFK",
  "carrier": "B6", "airline_name": "JetBlue Airways",
  "flights": [
    { "flight": 915,  "tailnum": "N653JB", "manufacturer": "AIRBUS",  "model": "A320-232",
      "seats": 200, "engines": 2, "dest": "SFO", "dest_name": "San Francisco Intl", "dest_tz": -8,
      "sched_dep_time": 2029, "dep_time": 1,  "sched_arr_time": 2359, "arr_time": 236, "distance": 2586 },
    { "flight": 1503, "tailnum": "N805JB", "manufacturer": "AIRBUS",  "model": "A320-232",
      "seats": 200, "engines": 2, "dest": "SJU", "dest_name": null, "dest_tz": null,
      "sched_dep_time": 2359, "dep_time": 2,  "sched_arr_time": 344,  "arr_time": 344, "distance": 1598 },
    { "flight": 234,  "tailnum": "N348JB", "manufacturer": "EMBRAER", "model": "ERJ 190-100 IGW",
      "seats": 20, "engines": 2, "dest": "BTV", "dest_name": "Burlington Intl", "dest_tz": -5,
      "sched_dep_time": 2245, "dep_time": 29, "sched_arr_time": 1,    "arr_time": 151, "distance": 266 }
  ] }
```

| date | carrier | airline_name | flights (repeating group) |
|---|---|---|---|
| 2013-07-01 | B6 | JetBlue Airways | {915, N653JB, AIRBUS, A320-232, 200, SFO, San Francisco Intl, 2029 …}, {1503, N805JB, …}, {234, N348JB, …} |
| 2013-07-01 | AA | American Airlines Inc. | {185, N324AA, BOEING, 767-223, 255, LAX, Los Angeles Intl, 2150 …} |

## 1NF — remove the repeating group

**Dependency removed: repeating group.** The `flights` list is split so that there is one row
per flight and every column holds one single value. Times stay as given for now.
Key: **(date, carrier, flight)**.

| date | carrier | flight | airline_name | tailnum | manufacturer | model | seats | dest | dest_name | dest_tz | sched_dep | dep_time | distance |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2013-07-01 | B6 | 915 | JetBlue Airways | N653JB | AIRBUS | A320-232 | 200 | SFO | San Francisco Intl | -8 | 2029 | 1 | 2586 |
| 2013-07-01 | B6 | 1503 | JetBlue Airways | N805JB | AIRBUS | A320-232 | 200 | SJU | — | — | 2359 | 2 | 1598 |
| 2013-07-01 | B6 | 234 | JetBlue Airways | N348JB | EMBRAER | ERJ 190-100 IGW | 20 | BTV | Burlington Intl | -5 | 2245 | 29 | 266 |
| 2013-07-01 | AA | 185 | American Airlines Inc. | N324AA | BOEING | 767-223 | 255 | LAX | Los Angeles Intl | -8 | 2150 | 44 | 2475 |

## 2NF — remove partial dependencies

**Dependency removed: partial dependency.** `airline_name` depends only on `carrier`, which is
only part of the key (date, carrier, flight), so it moves to **AIRLINES**. A surrogate key
`flight_id` replaces the composite key in the flight table; the old key stays as a UNIQUE rule.

**AIRLINES**

| carrier_code | airline_name |
|---|---|
| AA | American Airlines Inc. |
| B6 | JetBlue Airways |

**FLIGHT_SCHEDULES (2NF)**

| flight_id | carrier | flight | sched_dep_time | tailnum | manufacturer | model | seats | dest | dest_name | dest_tz |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | B6 | 915 | 2013-07-01 20:29 | N653JB | AIRBUS | A320-232 | 200 | SFO | San Francisco Intl | -8 |
| 2 | B6 | 1503 | 2013-07-01 23:59 | N805JB | AIRBUS | A320-232 | 200 | SJU | — | — |
| 3 | B6 | 234 | 2013-07-01 22:45 | N348JB | EMBRAER | ERJ 190-100 IGW | 20 | BTV | Burlington Intl | -5 |
| 4 | AA | 185 | 2013-07-01 21:50 | N324AA | BOEING | 767-223 | 255 | LAX | Los Angeles Intl | -8 |

## 3NF — remove transitive dependencies

Three transitive chains are still inside FLIGHT_SCHEDULES:

1. **flight_id → tailnum → model**: the model depends on the aircraft, not on the flight, so
   tail numbers move to **AIRCRAFT**.
2. **tailnum → model → manufacturer, seats, engines, wake category**: these describe the model,
   so they move to **AIRCRAFT_TYPES**; the manufacturer name (written 7 ways in the raw file)
   moves to **MANUFACTURERS** so each name is stored once.
3. **flight_id → dest → dest_name, dest_tz**: these describe the airport, so they move to
   **AIRPORTS**, and the flight keeps only `dest_airport_id` (and `origin_airport_id`).

**MANUFACTURERS**

| manufacturer_id | manufacturer_name |
|---|---|
| 1 | AIRBUS |
| 2 | BOEING |
| 3 | EMBRAER |

**AIRCRAFT_TYPES**

| aircraft_type_id | manufacturer_id | model_code | seat_count | engine_count | wake_category |
|---|---|---|---|---|---|
| 10 | 1 | A320-232 | 200 | 2 | M |
| 11 | 3 | ERJ 190-100 IGW | 20 | 2 | M |
| 12 | 2 | 767-223 | 255 | 2 | H |

**AIRCRAFT**

| aircraft_id | tail_number | aircraft_type_id | year_built |
|---|---|---|---|
| 101 | N653JB | 10 | 2007 |
| 102 | N805JB | 10 | 2012 |
| 103 | N348JB | 11 | 2012 |
| 104 | N324AA | 12 | 1986 |

**AIRPORTS**

| airport_id | faa_code | airport_name | utc_offset |
|---|---|---|---|
| 1 | JFK | John F Kennedy Intl | -5 |
| 2 | SFO | San Francisco Intl | -8 |
| 3 | BTV | Burlington Intl | -5 |
| 4 | LAX | Los Angeles Intl | -8 |
| 5 | SJU | SJU (not in source airports file) | — |

**FLIGHT_SCHEDULES (3NF)**

| flight_id | airline_id | flight_number | aircraft_id | origin_airport_id | dest_airport_id | sched_dep_time | actual_dep_time |
|---|---|---|---|---|---|---|---|
| 1 | B6 | 915 | 101 | 1 | 2 | 2013-07-01 20:29 | 2013-07-02 00:01 |
| 2 | B6 | 1503 | 102 | 1 | 5 | 2013-07-01 23:59 | 2013-07-02 00:02 |
| 3 | B6 | 234 | 103 | 1 | 3 | 2013-07-01 22:45 | 2013-07-02 00:29 |
| 4 | AA | 185 | 104 | 1 | 4 | 2013-07-01 21:50 | 2013-07-02 00:44 |

(Airline shown by code for readability; the column stores the surrogate `airline_id`.)

## Tables added from the business process (Phase I)

The raw data describes flights; the runway slot process adds operational entities that are
not in the CSV but are needed by the system. Each is already in 3NF because every non-key
column depends only on its own key:

| Table | Why it exists | Relationship |
|---|---|---|
| RUNWAYS | Runways of an airport, their length, wake limit and status | AIRPORTS 1 — 0..* RUNWAYS |
| GATES | Gates with size limit and status | AIRPORTS 1 — 0..* GATES |
| SYSTEM_USERS | Airline officers, controllers and managers | AIRLINES 1 — 0..* SYSTEM_USERS (officers) |
| WAKE_SEPARATION_RULES | Minimum minutes between leader and follower wake categories | lookup (leader, follower) |
| SLOT_REQUESTS | A request for runway time for one flight | FLIGHT_SCHEDULES 1 — 0..* SLOT_REQUESTS |
| RUNWAY_SLOTS | The runway time actually given for an approved request | SLOT_REQUESTS 1 — 0..1 RUNWAY_SLOTS; RUNWAYS 1 — 0..* RUNWAY_SLOTS |
| GATE_ASSIGNMENTS | A gate booked for a flight for a time window — resolves the **many-to-many** FLIGHTS ↔ GATES | FLIGHT_SCHEDULES 1 — 0..* GATE_ASSIGNMENTS *— 1 GATES |
| SLOT_AUDIT_LOGS | History of approvals, rejections, overrides and blocked conflicts | no FK on purpose: history must survive deletes |

## Final 3NF entity list (14 tables)
AIRLINES, AIRPORTS, MANUFACTURERS, AIRCRAFT_TYPES, AIRCRAFT, RUNWAYS, GATES, SYSTEM_USERS,
FLIGHT_SCHEDULES, WAKE_SEPARATION_RULES, SLOT_REQUESTS, RUNWAY_SLOTS, GATE_ASSIGNMENTS,
SLOT_AUDIT_LOGS (Phase VI adds HOLIDAYS and DML_AUDIT_LOG).

## Field mapping — every raw field (Phase IV cleaning checklist)

| Raw file.field | Target table.column | Conversion / note |
|---|---|---|
| flights.year, month, day | FLIGHT_SCHEDULES.sched_dep_time (date part) | 3 texts → one DATE |
| flights.sched_dep_time | FLIGHT_SCHEDULES.sched_dep_time (time part) | `hhmm` text → hours/minutes added to the date |
| flights.dep_delay | FLIGHT_SCHEDULES.actual_dep_time | actual = sched_dep_time + dep_delay minutes (handles midnight and `2400` exactly); `NA` → NULL |
| flights.dep_time | used only as a cross-check | must equal the `hhmm` of the computed actual_dep_time; then dropped (derivable) |
| flights.sched_arr_time | FLIGHT_SCHEDULES.sched_arr_time | `hhmm` → DATE, +1 day if earlier than departure |
| flights.arr_delay | FLIGHT_SCHEDULES.actual_arr_time | actual = sched_arr_time + arr_delay minutes; `NA` → NULL |
| flights.arr_time | used only as a cross-check | then dropped (derivable) |
| flights.carrier | AIRLINES.carrier_code → FLIGHT_SCHEDULES.airline_id | lookup to surrogate key |
| flights.flight | FLIGHT_SCHEDULES.flight_number | text → NUMBER |
| flights.tailnum | AIRCRAFT.tail_number → FLIGHT_SCHEDULES.aircraft_id | lookup; `NA` or unknown → NULL |
| flights.origin | AIRPORTS.faa_code → FLIGHT_SCHEDULES.origin_airport_id | lookup |
| flights.dest | AIRPORTS.faa_code → FLIGHT_SCHEDULES.dest_airport_id | lookup; 4 missing airports added |
| flights.air_time | FLIGHT_SCHEDULES.air_time_min | text → NUMBER; `NA` → NULL |
| flights.distance | FLIGHT_SCHEDULES.distance_mi | text → NUMBER |
| flights.hour, minute | dropped | duplicate of sched_dep_time |
| flights.time_hour | dropped | duplicate of date + hour (UTC text) |
| planes.tailnum | AIRCRAFT.tail_number | trim, upper |
| planes.year | AIRCRAFT.year_built | text → NUMBER; `NA` → NULL |
| planes.type | AIRCRAFT_TYPES.aircraft_class | text |
| planes.manufacturer | MANUFACTURERS.manufacturer_name | merge 7 spellings into 3 |
| planes.model | AIRCRAFT_TYPES.model_code | trim |
| planes.engines | AIRCRAFT_TYPES.engine_count | text → NUMBER |
| planes.seats | AIRCRAFT_TYPES.seat_count | text → NUMBER |
| planes.speed | AIRCRAFT_TYPES.cruise_speed | text → NUMBER; `NA` → NULL |
| planes.engine | AIRCRAFT_TYPES.engine_type | most frequent value per model |
| (derived from model) | AIRCRAFT_TYPES.wake_category, size_category | rule: widebody families (747/767/777/787/A330/A340/A350/A380) → H; seats ≥ 20 → M; else L |
| airlines.carrier | AIRLINES.carrier_code | trim |
| airlines.name | AIRLINES.airline_name | trim |
| airports.faa | AIRPORTS.faa_code | trim |
| airports.name | AIRPORTS.airport_name | trim |
| airports.lat, lon | AIRPORTS.latitude, longitude | text → NUMBER |
| airports.alt | AIRPORTS.altitude_ft | text → NUMBER |
| airports.tz | AIRPORTS.utc_offset | text → NUMBER |
| airports.dst | AIRPORTS.dst_flag | A / U / N |
| airports.tzone | AIRPORTS.time_zone | `NA` → NULL |
