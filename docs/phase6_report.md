# Phase VI Report — Advanced Programming and Auditing

**INEZA Lisa Gabrielle · 28527 · INSY 8311 (AUCA) · PDB `ineza_28527_runway_db`**
Project: Kigali Smart Airport — Runway Slot Scheduling and Conflict Prevention System

> Export this file to `docs/phase6_report.pdf` after adding your screenshots
> (VS Code "Markdown PDF", Word, or Google Docs → Download as PDF).
> Every `![…](…)` below is a screenshot **you** take on your own PDB.

## What was built
| Item | File |
|---|---|
| `HOLIDAYS` and `DML_AUDIT_LOG` tables | `plsql/triggers/20_holidays_and_audit_tables.sql` |
| Restriction function `pkg_dml_guard.fn_restriction_reason`, autonomous `log_attempt`, `check_dml` | `plsql/triggers/21_pkg_dml_guard.sql` |
| 7 simple statement triggers (`trg_<table>_guard`) on AIRLINES, AIRCRAFT, RUNWAYS, GATES, FLIGHT_SCHEDULES, SLOT_REQUESTS, GATE_ASSIGNMENTS | `plsql/triggers/22_trg_dml_guard_simple.sql` |
| Compound trigger `trg_runway_slots_guard` on RUNWAY_SLOTS | `plsql/triggers/23_trg_runway_slots_guard.sql` |
| Roles and users | `plsql/security/24_roles_and_users.sql` |
| Injection-safe search `fn_search_flights` | `plsql/security/25_sp_search_flights.sql` |
| Tests | `tests/phase6_tests.sql`, `tests/phase6_privilege_test.sql` |
| Audit queries | `queries/03_audit_log_queries.sql` |
| SQL Trace | `trace/run_trace.sql`, `trace/README.md` |

## 1. Holidays — what is "the upcoming month"?
`fn_restriction_reason` first checks the day of the week with `TO_CHAR(day,'DY','NLS_DATE_LANGUAGE=ENGLISH')`, so the result does not depend on the session language. If the day is a weekend, it looks for a holiday with
`holiday_date = today AND holiday_date BETWEEN today AND ADD_MONTHS(today, 1)`.
The window is *today up to the same day next month*. `ADD_MONTHS` handles month ends: 31 January + 1 month = 28/29 February. It also handles the year change: 20 December 2026 + 1 month = 20 January 2027. The test on Saturday 2 January 2027 ("Day after New Year") is denied, which proves the year change works. Managers keep the table filled with the next months' holidays.

## 2. Why a compound trigger?
The rule is checked once per statement by simple `BEFORE STATEMENT` triggers. On `RUNWAY_SLOTS`, though, we also want **one** audit row per statement that holds the **real number of rows changed**. A simple BEFORE STATEMENT trigger runs before any row exists, so it cannot count. A row trigger would write one audit row per row. A separate AFTER STATEMENT trigger cannot see a counter kept by a row trigger without a helper package.
The compound trigger shares `g_rows` across its timing points: BEFORE STATEMENT denies, AFTER EACH ROW counts, AFTER STATEMENT logs ALLOWED with the count.
A second compound trigger (`trg_runway_slots_rules`, Phase V) solves the **mutating-table** problem (ORA-04091): a row trigger cannot query RUNWAY_SLOTS to look for double bookings, so it collects the rows and checks them in AFTER STATEMENT.

## 3. A denied change is rolled back — how is it still logged?
`pkg_dml_guard.log_attempt` is declared `PRAGMA AUTONOMOUS_TRANSACTION`. It inserts the audit row and commits in its **own** transaction. The trigger then raises ORA-20200, which rolls back only the user's statement. The audit row stays.
Proof: the 8 test attempts appear in `DML_AUDIT_LOG` with result DENIED or ALLOWED, the user `INEZA_ADMIN`, the time, table, operation and message, even though every test change was rolled back.

![Audit log after the tests](../screenshots/phase6_audit_log.png)

## 4. Performance — TKPROF comparison
`trace/run_trace.sql` sets the same status on the 325 flights of 2 July 2013 in two ways.
The figures below come from the verification run while the scripts were being written. **Replace them with the numbers from your own `trace/tkprof_txn_a.txt` / `tkprof_txn_b.txt`.**

| UPDATE statement | Parse | Execute | Fetch | Query gets | Current gets | Rows |
|---|---|---|---|---|---|---|
| A: loop, one UPDATE per row | 1 | **325** | 0 | 650 | 333 | 325 |
| B: one set-based UPDATE | 1 | **1** | 0 | 31 | 333 | 325 |

Parse is 1 in both cases: the loop reuses one cursor with a bind variable, so there is no hard parse per row. A executes 325 times and reads 21× more blocks (650 vs 31 query gets), plus a PL/SQL↔SQL context switch per row and the fetches of the driving cursor. B does the same work in one execution through `idx_flight_schedules_dep_day`.
**Change made:** bulk work in the system uses set-based SQL or `BULK COLLECT` + `FORALL` (`reconcile_flight_delays`). Row-by-row processing is kept only where every row needs its own decision (`allocate_pending_requests`, where each slot depends on the previous one).

## 5. Access control — who can do what
| Account / role | Can | Cannot |
|---|---|---|
| `ineza_admin` (owner, DBA) | Everything; set a test date | — (still subject to the weekday rule) |
| `runway_atc_role` → `atc_app_user` | Run `pkg_runway_mgmt`, `fn_search_flights`; read timeline and alert views | Any direct INSERT/UPDATE/DELETE on tables; run `pkg_dml_guard` |
| `runway_readonly_role` → `airline_viewer` | Read `vw_airline_slot_board`, `vw_daily_runway_summary` | Any DML (the view is WITH READ ONLY) |
| `intruder_user` | Connect | See or change anything (ORA-00942) |
Enforced with roles and object grants (least privilege). Applications get no table privileges, so every change goes through the package, and therefore through the triggers. Privilege test results: `tests/results/phase6_privilege_test.txt`.

![Blocked user](../screenshots/phase6_privileges.png)

## 6. SQL injection
**Where it could happen:** any dynamic SQL that joins user text into a statement. In this project that is the flight search (`fn_search_flights`, used by the app) and the app's own queries.
**Test:** the input `B6' OR '1'='1`.
- Through string concatenation (demonstration block only, never deployed), it returned **all 2,206 flights**.
- Through `fn_search_flights`, it returned **0 rows**, because the value is a bind variable (`:carrier`) and is compared as plain text.
- An injected sort column (`flight_number; DROP TABLE airlines`) is rejected by the allow-list and `DBMS_ASSERT.SIMPLE_SQL_NAME` (ORA-20105).

**Prevention:** bind variables everywhere, including all Streamlit queries (python-oracledb `:name` binds); an allow-list plus DBMS_ASSERT for identifiers; least-privilege accounts.

![SQL injection test](../screenshots/phase6_sql_injection.png)

## 7. Testing a date-dependent rule on a weekday
`pkg_dml_guard.set_test_date(date)` sets a package variable, so the simulated date lasts only for that session. `tests/phase6_tests.sql` runs each case under a chosen date: Monday, Wednesday and Friday are denied; Saturday and Sunday are allowed; Boxing Day (a Saturday) and 2 January 2027 are denied. EXECUTE on `pkg_dml_guard` is never granted, so application users cannot fake the date. The audit row also stores `rule_date`, so a simulated test is visible as such in the log.

| Test | Result |
|---|---|
| INSERT, UPDATE, DELETE on a weekday denied | PASS (4 cases) |
| INSERT on a weekend allowed | PASS (2 cases) |
| INSERT on a holiday denied | PASS (2 cases) |
| Every attempt in the audit log with user name | PASS |
| Clear error message | "INSERT on AIRLINES denied for INEZA_ADMIN: changes are not allowed on a weekday (Monday 14 Dec 2026). Try again on a weekend that is not a holiday." |
| SQL injection attempt fails | PASS |
| User without privileges blocked | PASS (ORA-00942, ORA-41900) |

![Phase VI tests](../screenshots/phase6_tests.png)

## 8. Feedback
*(Write this in your own words. Points you may want to cover:)*
- **Worked well:** autonomous logging made the audit trail reliable; the compound trigger kept the audit log to one row per statement.
- **Difficult:** testing a rule that depends on today's date; the mutating-table error when checking RUNWAY_SLOTS from a row trigger.
- **With more time:** move the test-date switch into an application context with stricter control, add Oracle Unified Auditing, and alert managers by e-mail about repeated denied attempts.
