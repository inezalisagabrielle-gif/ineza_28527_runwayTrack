# Kigali Smart Airport — Runway Slot Scheduling and Conflict Prevention System

| | |
|---|---|
| **Student** | INEZA Lisa Gabrielle |
| **Student ID** | 28527 |
| **Course** | INSY 8311 · Database Development with PL/SQL |
| **Instructor** | Eric Maniraguha |
| **Institution** | Adventist University of Central Africa (AUCA) |
| **PDB** | `ineza_28527_runway_db` (admin user `ineza_admin`) |

---

## 1. Problem statement
Small and mid-sized international airports such as Kigali International Airport handle many arrival and departure requests that cluster around peak hours. When runway slots and gates are managed in disconnected spreadsheets or manual logs, the result is double bookings, missed buffer times, and extra fuel burned in holding patterns. Manual records also cannot automatically enforce the mandatory **wake-turbulence separation** between aircraft types (for example a Light aircraft behind a Heavy jet).

## 2. Objectives
- **Main objective:** a centralized Oracle PL/SQL database that automates runway slot allocation and prevents double-booking conflicts in real time.
- **Specific objectives:**
  1. A normalized 3NF schema for runways, aircraft wake categories, flight schedules, slot requests, gates and audit logs.
  2. PL/SQL triggers and packages that enforce wake-turbulence separation and block overlapping slots.
  3. An interactive user interface, connected live to Oracle, where controllers manage slots and see conflict alerts.

## 3. Data source
| | |
|---|---|
| Dataset | **nycflights13**: every flight that departed New York (EWR, JFK, LGA) in 2013, with aircraft, airline and airport files |
| Link | https://pypi.org/project/nycflights13/ (mirrors https://github.com/tidyverse/nycflights13) |
| Licence | CC0 1.0 (public domain; US BTS / FAA data) |
| Size | 336,776 flights · 3,322 aircraft · 16 airlines · 1,458 airports (4 CSV files, ~31 MB) |
| Details | [data/dataset_card.md](data/dataset_card.md): quality report with counts, anonymisation, subset used |

*Change from Phase 0:* the Kaggle dataset named in the proposal needs a login to download. `nycflights13` has the same kind of data plus aircraft models, which the system needs to derive wake categories. JFK serves as the model airport; the same rules apply to Kigali.

## 4. Business process (Phase I)
Modeled in **draw.io (BPMN swimlanes)** with four lanes: Airline Operations Officer, Runway Management System (Oracle PL/SQL), Air Traffic Controller, and Airport Operations Manager.
- Editable diagram: [business_process_diagram.drawio](docs/business_process/business_process_diagram.drawio)
- [Diagram (PDF)](docs/business_process/business_process_diagram.pdf) · [Explanation (PDF)](docs/business_process/business_process_explanation.pdf)

Summary: the airline submits a slot request; the system checks runway status, double booking and wake separation; it allocates, flags for a controller, or rejects with a reason; the controller may override and assigns a gate; every decision is logged. A withdrawn request is a logical delete (status `CANCELLED`).

## 5. Database design (Phase II / IV)
![ERD](docs/design/erd.png)

- [Normalization UNF → 3NF with real rows](docs/design/normalization.md)
- [Data dictionary, FK delete rules, indexes, views](docs/design/data_dictionary.md)
- ERD source: [erd.mmd](docs/design/erd.mmd) (Mermaid) · [erd_render.py](docs/design/erd_render.py)

**14 tables (3NF):** AIRLINES, AIRPORTS, MANUFACTURERS, AIRCRAFT_TYPES, AIRCRAFT, RUNWAYS, GATES, SYSTEM_USERS, WAKE_SEPARATION_RULES, FLIGHT_SCHEDULES, SLOT_REQUESTS, RUNWAY_SLOTS, GATE_ASSIGNMENTS, SLOT_AUDIT_LOGS. Phase VI adds HOLIDAYS and DML_AUDIT_LOG.
**Loaded:** 2,206 JFK departures (1–7 July 2013), 3,322 aircraft, 135 aircraft types, 1,462 airports, 4 runways, 40 gates, and 1,828 slot requests for 1–6 July. 7 July is kept free so new requests can be made live in the app.

## 6. How to run (in order)
Prerequisites: Oracle 19c or later (tested on Oracle Database 23ai Free), SQL*Plus or SQLcl, and this repository on the database server (or the CSV files copied there). **Run every script from the repository root.**

| # | Connect as | Run | Phase |
|---|---|---|---|
| 1 | SYSDBA (CDB root) | `@database/setup/01_create_pdb.sql` | III: PDB, save state, EM Express port 5527 |
| 2 | SYSDBA | `@database/setup/02_create_user.sql` | III: `ineza_admin` + DBA |
| 3 | SYSDBA | `@database/setup/03_tablespaces.sql` | III: runway_data / runway_idx / runway_temp |
| 4 | SYSDBA | `@database/setup/04_archive_log.sql` | III: show archive mode (enable only locally) |
| 5 | SYSDBA | `@database/setup/05_verify.sql` | III: verification output |
| 6 | `ineza_admin@//localhost:1521/ineza_28527_runway_db` | `@run_all.sql` (asks for the folder holding the CSV files, then app-user passwords) | IV–VI: build, load, test everything |
| 7 | `ineza_admin` | `@trace/run_trace.sql`, then TKPROF ([trace/README.md](trace/README.md)) | VI |
| 8 | `sql /nolog` | `@tests/phase6_privilege_test.sql` | VI: blocked users |
| 9 | shell | `cd innovation && streamlit run app.py` ([innovation/README.md](innovation/README.md)) | VII |

Passwords are never stored in the repository; the scripts prompt for them. Results are spooled to `tests/results/`.
> **Weekday rule:** once Phase VI is installed, any INSERT/UPDATE/DELETE on a weekday or holiday is denied. That includes re-running the Phase IV/V test scripts. Run them on a weekend, or (owner only) first run `EXEC pkg_dml_guard.set_test_date(DATE '2026-12-19')`.

## 7. PL/SQL, triggers and security (Phases V–VI)
Details: [plsql/README.md](plsql/README.md) and [docs/phase6_report.md](docs/phase6_report.md).
- **Package `pkg_runway_mgmt`:**
  - `submit_request` and `assign_slot`: the latter finds the earliest safe runway and minute, flags the request for a controller after 15 min, and allows an ATC override.
  - `cancel_slot` (logical delete) and `assign_gate` (size-aware, IN OUT).
  - `allocate_pending_requests`: explicit cursor + BULK COLLECT LIMIT, commit per batch.
  - `reconcile_flight_delays`: BULK COLLECT + FORALL.
  - Private helpers: `log_event`, `find_best_slot`.
- **Constants:** `pkg_runway_const` holds settings, error codes and named exceptions.
- **Functions:** `fn_get_wake_category` (lookup), `fn_calculate_wake_buffer` (calculation, RESULT_CACHE), `fn_check_slot_conflict`, `fn_check_wake_separation` and `fn_is_runway_suitable` (validation).
- **Procedures:** `sp_register_flight` (OUT), `sp_update_flight_status` (transaction with SAVEPOINT), `sp_set_runway_status` (OUT ×2), `sp_propose_slot_time` (IN OUT).
- **Window functions:** RANK, LAG, LEAD, running SUM and moving AVG, NTILE and RATIO_TO_REPORT, each answering a business question.
- **Rule triggers:** the compound trigger `trg_runway_slots_rules` blocks double booking, unsafe separation and closed runways even for direct DML, avoiding the mutating-table error. `trg_audit_slot_changes` logs every slot change.
- **Weekday/holiday rule:** 7 simple statement triggers, plus the compound trigger `trg_runway_slots_guard` that writes one audit row with the real row count. `pkg_dml_guard.fn_restriction_reason` checks weekdays and the holidays of the upcoming month.
- **Audit:** `DML_AUDIT_LOG` records the user, time, table, operation, result (ALLOWED/DENIED) and message. It is written by an **autonomous transaction**, so denied attempts survive the rollback. `SLOT_AUDIT_LOGS` holds the business events.
- **Security:**
  - Least-privilege roles (`runway_atc_role`, `runway_readonly_role`); app users have no table DML.
  - **Bind variables** everywhere, plus an allow-list and `DBMS_ASSERT` for dynamic identifiers.
  - The injection attempt `B6' OR '1'='1` returns 0 rows.
- **Tests:**
  - 15 constraint violations rejected.
  - CASCADE, SET NULL and NO ACTION demonstrated.
  - 34 Phase V cases (normal / edge / invalid + rollback proof).
  - 11 Phase VI checks.

## 8. Innovation (Phase VII): Streamlit user interface
**What:** a web app connected live to the PDB with python-oracledb. Its pages:
- the runway timeline as a Gantt chart coloured by wake category, with KPIs;
- slot requests that call `pkg_runway_mgmt.submit_request` / `assign_slot` / `cancel_slot`, including ATC override;
- conflict alerts;
- an audit and security dashboard showing ALLOWED/DENIED attempts per user and day.

**Tool:** Streamlit 1.68 + python-oracledb 26 (thin mode) + Altair. Folder: [innovation/](innovation/).
**Why not APEX (named in Phase 0):** APEX needs a separate APEX + ORDS installation on the database. Streamlit runs against any PDB with one `pip install`. Either way the business rules stay in PL/SQL: the app only calls the package and reads views. On a weekday it gets the same ORA-20200 denial as SQL Developer.

## 9. Data pipeline
![Data pipeline](docs/pipeline/data_pipeline.png)

Raw CSV (data/raw) → quality report and 3NF design → PDB and tablespaces → external tables → text staging → 23 counted cleaning steps → 14 3NF tables → PL/SQL business logic and batch allocation → triggers and audit → Streamlit app → timeline, alerts and audit dashboard.

## 10. Challenges and how they were solved
| Challenge | Solution |
|---|---|
| Kaggle needs a login | Switched to the CC0 `nycflights13` dataset; documented in the dataset card |
| Times stored as `hhmm` text, `2400`, overnight flights | Actual time = scheduled time + delay minutes (exact, handles midnight); checked against `dep_time`: 0 mismatches |
| 7 spellings of 3 manufacturers; implausible seat counts | Merged in staging (518 rows); wake category derived from the model family instead of the seat count |
| 721 tail numbers missing from planes.csv | `aircraft_id` NULL + default wake category MEDIUM (constant) |
| Checking RUNWAY_SLOTS from its own trigger (ORA-04091) | Compound trigger checks in AFTER STATEMENT |
| A denied change rolls back its own audit row | Autonomous-transaction logging |
| Testing a date-dependent rule on a weekday | Session-level simulated date, owner-only package |
| SQL*Plus line-continuation trap (`-` at line end) | Found in testing; prompts rewritten, `SET EXITCOMMIT OFF` in risky scripts |

## 11. Future work
- Arrivals and departures on the same runway with mixed-mode separation, so the model covers real Kigali operations.
- Load real Kigali (HRYR) schedules and runway 10/28 data.
- A DBMS_SCHEDULER job that runs `allocate_pending_requests` every 5 minutes and e-mails controllers about FLAGGED requests.
- Weather (wind and visibility) as an input to runway choice; the `weather.csv` file is already in the source dataset.
- Oracle Unified Auditing and an alert after repeated denied attempts by the same user.

## 12. Repository structure
```text
.
├── README.md · run_all.sql
├── data/                 raw/ (4 CSV) · dataset_card.md
├── docs/
│   ├── business_process/ Phase I diagram + explanation
│   ├── design/           normalization.md · erd.png · erd.mmd · data_dictionary.md
│   ├── pipeline/         data_pipeline.png
│   ├── presentation/     final presentation (.pptx)
│   └── phase6_report.md  (export to phase6_report.pdf with screenshots)
├── database/setup/       00_config.sql … 05_verify.sql
├── database/ddl/         01_create_tables … 04_views
├── database/dml/         05_staging_load · 06_clean · 07_load_tables
├── database/tests/       08_constraint_tests · 09_cascade_tests · 10_validation
├── plsql/                packages/ · functions/ · procedures/ · triggers/ · security/ · analytics/
├── queries/              test queries · explain plan · audit log queries
├── tests/                Phase V/VI tests · results/ (spooled output)
├── trace/                run_trace.sql · TKPROF output
├── innovation/           Streamlit app · README.md · screenshots/
└── screenshots/          evidence checklist (README.md)
```

## 13. References (APA)
- Wickham, H. (2021). *nycflights13: Flights that departed NYC in 2013* (Version 1.0.2) [Data set]. https://github.com/tidyverse/nycflights13
- Chow, M. (2020). *nycflights13* (Version 0.0.3) [Python package]. PyPI. https://pypi.org/project/nycflights13/
- Bureau of Transportation Statistics. (2014). *Airline on-time performance data* [Data set]. U.S. Department of Transportation. https://www.transtats.bts.gov
- International Civil Aviation Organization. (2016). *Procedures for air navigation services: Air traffic management* (Doc 4444, 16th ed.). ICAO.
- Oracle. (2024). *Oracle Database PL/SQL language reference, 23ai*. https://docs.oracle.com/en/database/oracle/oracle-database/23/lnpls/
- Oracle. (2024). *Oracle Database SQL language reference, 23ai*. https://docs.oracle.com/en/database/oracle/oracle-database/23/sqlrf/
- Streamlit Inc. (2025). *Streamlit documentation*. https://docs.streamlit.io
