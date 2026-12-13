# SQL Trace and TKPROF (Phase VI)

`run_trace.sql` traces two transactions that produce the **same result** on the 325 flights of 2 July 2013:

| | Transaction A | Transaction B |
|---|---|---|
| Method | PL/SQL loop, one `UPDATE … WHERE flight_id = :id` per row | One set-based `UPDATE … WHERE TRUNC(sched_dep_time) = :day` |
| Expected in TKPROF | UPDATE: **execute count = 325**, plus the cursor's SELECT with fetches; a context switch per row | UPDATE: **execute count = 1**; uses `idx_flight_schedules_dep_day` |

## Steps
1. Connect as `ineza_admin` to `ineza_28527_runway_db` and run `@trace/run_trace.sql`. It prints the two trace file paths.
2. On the database server (for Docker: `docker exec -it <container> bash`), run:
   ```bash
   tkprof <path>/..._runway_txn_a.trc trace/tkprof_txn_a.txt sys=no sort=exeela,fchela
   tkprof <path>/..._runway_txn_b.trc trace/tkprof_txn_b.txt sys=no sort=exeela,fchela
   ```
3. Commit `tkprof_txn_a.txt` and `tkprof_txn_b.txt` to this folder, and copy the parse / execute / fetch rows of each UPDATE into `docs/phase6_report.md` (question 4).

The output files must come from **your own PDB**. Nothing in this folder is pre-filled.
