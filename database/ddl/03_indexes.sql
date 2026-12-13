-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/ddl/03_indexes.sql
-- Purpose : Phase IV Task 5: indexes on FK and frequently searched columns, stored in RUNWAY_IDX.
-- =====================================================================
-- FK columns that are already the LEADING column of a PK/UNIQUE index need no
-- extra index: aircraft_types.manufacturer_id (uq_aircraft_types_model),
-- runways.airport_id (uq_runways_code), gates.airport_id (uq_gates_code),
-- flight_schedules.airline_id (uq_flight_schedules_flight),
-- runway_slots.request_id (uq_runway_slots_request).

-- FK indexes (joins + avoid full scan/lock of the child on parent delete)
-- join aircraft -> model (wake category)
CREATE INDEX idx_aircraft_aircraft_type_id      ON aircraft (aircraft_type_id)          TABLESPACE runway_idx;
-- SET NULL on airline delete
CREATE INDEX idx_system_users_airline_id        ON system_users (airline_id)            TABLESPACE runway_idx;
-- SET NULL on aircraft delete; wake lookups
CREATE INDEX idx_flight_schedules_aircraft_id   ON flight_schedules (aircraft_id)       TABLESPACE runway_idx;
-- filter flights of our airport
CREATE INDEX idx_flight_schedules_origin_id     ON flight_schedules (origin_airport_id) TABLESPACE runway_idx;
-- destination reports
CREATE INDEX idx_flight_schedules_dest_id       ON flight_schedules (dest_airport_id)   TABLESPACE runway_idx;
-- CASCADE from flight; flight -> requests
CREATE INDEX idx_slot_requests_flight_id        ON slot_requests (flight_id)            TABLESPACE runway_idx;
-- SET NULL on runway delete
CREATE INDEX idx_slot_requests_runway_id        ON slot_requests (runway_id)            TABLESPACE runway_idx;
-- SET NULL on user delete
CREATE INDEX idx_slot_requests_requested_by     ON slot_requests (requested_by)         TABLESPACE runway_idx;
-- SET NULL on user delete
CREATE INDEX idx_runway_slots_approved_by       ON runway_slots (approved_by)           TABLESPACE runway_idx;
-- CASCADE from flight
CREATE INDEX idx_gate_assignments_flight_id     ON gate_assignments (flight_id)         TABLESPACE runway_idx;
-- SET NULL on user delete
CREATE INDEX idx_gate_assignments_assigned_by   ON gate_assignments (assigned_by)       TABLESPACE runway_idx;

-- Composite indexes (also cover their FK as leading column)
-- conflict + separation search per runway in time order
CREATE INDEX idx_runway_slots_runway_start      ON runway_slots (runway_id, slot_start) TABLESPACE runway_idx;
-- free-gate search per gate in time order
CREATE INDEX idx_gate_assignments_gate_from     ON gate_assignments (gate_id, assigned_from) TABLESPACE runway_idx;
-- batch: PENDING requests in time order
CREATE INDEX idx_slot_requests_status_time      ON slot_requests (request_status, requested_time) TABLESPACE runway_idx;

-- Function-based index
-- "flights of day X" reports
CREATE INDEX idx_flight_schedules_dep_day       ON flight_schedules (TRUNC(sched_dep_time)) TABLESPACE runway_idx;
-- Unique function-based index: an airline name cannot be entered twice in different case
CREATE UNIQUE INDEX idx_airlines_upper_name     ON airlines (UPPER(airline_name)) TABLESPACE runway_idx;

-- Proof
COLUMN index_name FORMAT A36
COLUMN table_name FORMAT A20
SELECT index_name, table_name, uniqueness, index_type, tablespace_name, status
  FROM user_indexes ORDER BY table_name, index_name;
