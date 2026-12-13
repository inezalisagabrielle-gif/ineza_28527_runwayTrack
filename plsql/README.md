# Phase V — PL/SQL Development (design answers)

**INEZA Lisa Gabrielle · 28527 · INSY 8311 · PDB `ineza_28527_runway_db`**

Run order (from the repository root, as `ineza_admin`):
`@plsql/run_phase5.sql` → `@plsql/run_batch_allocation.sql` → `@tests/phase5_tests.sql` → `@plsql/analytics/window_function_analyses.sql`

## Objects

| # | Object | Type | Parameters | Business task |
|---|---|---|---|---|
| 01 | `pkg_runway_const` | package spec | — | All constants, error numbers and named exceptions |
| 02 | `fn_get_wake_category` | function (lookup) | IN flight_id | H/M/L of the aircraft flying a flight |
| 03 | `fn_calculate_wake_buffer` | function (calculation) | IN leader, follower | Minutes a follower must wait (RESULT_CACHE) |
| 04 | `fn_check_slot_conflict` | function (validation) | IN runway, start, end, exclude | Double booking? Y/N |
| 05 | `fn_check_wake_separation` | function (validation) | IN runway, start, wake, exclude | NULL if safe, else the reason |
| 06 | `fn_is_runway_suitable` | function (validation) | IN runway, wake | Runway OPEN and long enough? Y/N |
| 07 | `sp_register_flight` | procedure | 7 IN, **OUT** flight_id | Register a flight from business codes |
| 08 | `sp_update_flight_status` | procedure | IN | Status change; CANCELLED releases request + slot in one transaction |
| 09 | `sp_set_runway_status` | procedure | IN, **OUT** old status, **OUT** released | Close a runway and re-queue its future slots |
| 10 | `sp_propose_slot_time` | procedure | **IN OUT** slot_time, OUT shift | First safe minute on one runway |
| 11 | `pkg_runway_mgmt` | package | see spec | `submit_request`, `assign_slot`, `cancel_slot`, `assign_gate` (IN OUT gate), `allocate_pending_requests` (explicit cursor + BULK COLLECT LIMIT), `reconcile_flight_delays` (BULK COLLECT + FORALL), `log_blocked_conflict` (autonomous). **Private:** `log_event`, `find_best_slot` |
| 12 | `trg_runway_slots_rules` | compound trigger | — | Blocks double booking, unsafe separation and unusable runways even for direct DML |
| 13 | `trg_audit_slot_changes` | row trigger | — | Logs every slot UPDATE/DELETE |

## 1. Which problem does each subprogram solve, and why in the database?
Each row above names its task. The rules (no double booking, wake separation, runway limits) must hold no matter who writes the data: SQL Developer, the Streamlit app, or a future APEX page. In the database they are written once, run next to the data with no network round-trips per check, and cannot be bypassed: the compound trigger re-checks even a direct `INSERT INTO runway_slots`.

## 2. How does the code survive column type or size changes?
Every parameter and variable is anchored with `%TYPE` / `%ROWTYPE` (for example `p_flight_id IN flight_schedules.flight_id%TYPE`, `r_req slot_requests%ROWTYPE`). If `flight_number` grows from NUMBER(5) to NUMBER(6), the code recompiles automatically and keeps working.

## 3. Which values might change, and how are they kept out of the code?
Slot length, default wake category, the automatic/maximum shift (15/120 min), the gate window (45/15 min), delay tolerance and batch size are constants in `pkg_runway_const`. Separation minutes live in the `WAKE_SEPARATION_RULES` table, so a manager changes a rule with one UPDATE and no code change. Runway limits and status live in `RUNWAYS`.

## 4. Which errors can occur, and what does the user see?
| Situation | Oracle error | User message (example) |
|---|---|---|
| Unknown flight / runway / request | NO_DATA_FOUND | ORA-20104 "Flight 123 does not exist." |
| Duplicate flight | DUP_VAL_ON_INDEX | ORA-20105 "Flight B6 9999 is already registered at that time." |
| Bad status / category | ORA-02290 check | ORA-20105 "Runway status must be OPEN, CLOSED or MAINTENANCE." |
| Double booking | user-defined `e_slot_conflict` | ORA-20101 "Double booking: runway 1 is already booked at 10:05." |
| Unsafe separation | `e_insufficient_separation` | ORA-20102 "A L aircraft needs 3 min behind the H aircraft of slot 42…" |
| Runway closed / too short | `e_runway_unusable` | ORA-20103 |
| No gate | — | ORA-20107 "No free gate large enough (size L) between 09:15 and 10:15." |
Every subprogram has an exception section. Unexpected errors are re-raised after `ROLLBACK TO SAVEPOINT`, so nothing half-done stays behind.

## 5. Where does COMMIT happen?
In the **caller**. The app (or test script) calls `submit_request` and then `assign_slot`, and commits only if both succeed, so the two steps form one unit. Procedures use `SAVEPOINT` / `ROLLBACK TO` to undo only their own work on error. The one exception is `allocate_pending_requests`: it is a long batch job, so it commits after every batch of 100. A failure then loses at most one batch, and the job can simply be run again because it only picks up PENDING requests.

## 6. What do the window functions tell the business?
See `analytics/window_function_analyses.sql`:
- **A1 RANK:** top 3 airlines per day. These are the airlines to negotiate peak-hour schedules with.
- **A2 LAG:** the real gap between consecutive departures per runway. The tightest pairs show where separation is at its minimum.
- **A3 running total + moving average:** how demand builds through the day. This shows when to open the extra runway.
- **A4 LEAD:** flights shifted furthest from their requested time, and the flight that followed them. These are schedule changes to propose to airlines.
- **A5 NTILE + RATIO_TO_REPORT:** airlines in the worst delay quartile and their share of traffic. These airlines need slot-adherence warnings.

## 7. How is clean compilation proved?
`run_phase5.sql` ends with `SELECT … FROM user_objects WHERE status <> 'VALID'` and `SELECT … FROM user_errors`. Both must return *no rows selected*. Each script also has `SHOW ERRORS`.

## 8. Naming convention
| Object | Pattern | Example |
|---|---|---|
| Package | `pkg_<area>` | `pkg_runway_mgmt` |
| Procedure | `sp_<verb>_<noun>` (packaged: `<verb>_<noun>`) | `sp_set_runway_status` |
| Function | `fn_<verb/what>` | `fn_check_slot_conflict` |
| Trigger | `trg_<table>_<purpose>` | `trg_runway_slots_rules` |
| Cursor | `c_<what>` | `c_pending` |
| Exception | `e_<problem>` | `e_slot_conflict` |
| Parameter / local / record / constant / global | `p_` / `v_` / `r_` / `c_` / `g_` | `p_request_id`, `v_wake` |
A convention lets a reader tell a parameter from a column at a glance (`p_flight_id` vs `flight_id`). It avoids name-capture bugs inside SQL, and makes objects easy to find in `USER_OBJECTS`.

## Testing
`tests/phase5_tests.sql` records 34 cases (NORMAL / EDGE / INVALID for every subprogram, the trigger, and a rollback proof) in the table `TEST_RESULTS`, with expected value, actual value and PASS/FAIL. It writes them to `tests/results/phase5_tests.txt`. All test changes are rolled back afterwards; only the results are kept.
Rollback proof: `sp_update_flight_status(…, 'LOST')` fails part-way, and the test checks that the flight's approved request is still unchanged.
