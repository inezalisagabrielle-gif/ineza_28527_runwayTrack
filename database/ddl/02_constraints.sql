-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : database/ddl/02_constraints.sql
-- Purpose : Phase IV Task 3/4: named FOREIGN KEY, UNIQUE and CHECK constraints with the chosen delete rules.
-- =====================================================================
-- ===================== UNIQUE ========================================
ALTER TABLE airlines        ADD CONSTRAINT uq_airlines_carrier_code UNIQUE (carrier_code) USING INDEX TABLESPACE runway_idx;
ALTER TABLE airports        ADD CONSTRAINT uq_airports_faa_code     UNIQUE (faa_code)     USING INDEX TABLESPACE runway_idx;
ALTER TABLE manufacturers   ADD CONSTRAINT uq_manufacturers_name    UNIQUE (manufacturer_name) USING INDEX TABLESPACE runway_idx;
ALTER TABLE aircraft_types  ADD CONSTRAINT uq_aircraft_types_model  UNIQUE (manufacturer_id, model_code) USING INDEX TABLESPACE runway_idx;
ALTER TABLE aircraft        ADD CONSTRAINT uq_aircraft_tail_number  UNIQUE (tail_number)  USING INDEX TABLESPACE runway_idx;
ALTER TABLE runways         ADD CONSTRAINT uq_runways_code          UNIQUE (airport_id, runway_code) USING INDEX TABLESPACE runway_idx;
ALTER TABLE gates           ADD CONSTRAINT uq_gates_code            UNIQUE (airport_id, gate_code)   USING INDEX TABLESPACE runway_idx;
ALTER TABLE system_users    ADD CONSTRAINT uq_system_users_username UNIQUE (username)     USING INDEX TABLESPACE runway_idx;
ALTER TABLE wake_separation_rules ADD CONSTRAINT uq_wake_rules_pair UNIQUE (leader_category, follower_category) USING INDEX TABLESPACE runway_idx;
ALTER TABLE flight_schedules ADD CONSTRAINT uq_flight_schedules_flight UNIQUE (airline_id, flight_number, sched_dep_time) USING INDEX TABLESPACE runway_idx;
ALTER TABLE runway_slots    ADD CONSTRAINT uq_runway_slots_request  UNIQUE (request_id)   USING INDEX TABLESPACE runway_idx;

-- ===================== CHECK =========================================
ALTER TABLE airlines   ADD CONSTRAINT ck_airlines_is_active    CHECK (is_active IN ('Y','N'));
ALTER TABLE airlines   ADD CONSTRAINT ck_airlines_carrier_code CHECK (carrier_code = UPPER(TRIM(carrier_code)));
ALTER TABLE airports   ADD CONSTRAINT ck_airports_latitude     CHECK (latitude  BETWEEN -90  AND 90);
ALTER TABLE airports   ADD CONSTRAINT ck_airports_longitude    CHECK (longitude BETWEEN -180 AND 180);
ALTER TABLE airports   ADD CONSTRAINT ck_airports_dst_flag     CHECK (dst_flag IN ('A','U','N'));
ALTER TABLE aircraft_types ADD CONSTRAINT ck_aircraft_types_wake_category CHECK (wake_category IN ('H','M','L'));
ALTER TABLE aircraft_types ADD CONSTRAINT ck_aircraft_types_size_category CHECK (size_category IN ('S','M','L'));
ALTER TABLE aircraft_types ADD CONSTRAINT ck_aircraft_types_engine_count  CHECK (engine_count BETWEEN 0 AND 8);
ALTER TABLE aircraft_types ADD CONSTRAINT ck_aircraft_types_seat_count    CHECK (seat_count BETWEEN 1 AND 900);
ALTER TABLE aircraft   ADD CONSTRAINT ck_aircraft_year_built   CHECK (year_built BETWEEN 1900 AND 2100);
ALTER TABLE runways    ADD CONSTRAINT ck_runways_length_m      CHECK (length_m BETWEEN 500 AND 6000);
ALTER TABLE runways    ADD CONSTRAINT ck_runways_max_wake      CHECK (max_wake_category IN ('H','M','L'));
ALTER TABLE runways    ADD CONSTRAINT ck_runways_runway_status CHECK (runway_status IN ('OPEN','CLOSED','MAINTENANCE'));
ALTER TABLE gates      ADD CONSTRAINT ck_gates_max_size        CHECK (max_size_category IN ('S','M','L'));
ALTER TABLE gates      ADD CONSTRAINT ck_gates_gate_status     CHECK (gate_status IN ('AVAILABLE','CLOSED','MAINTENANCE'));
ALTER TABLE system_users ADD CONSTRAINT ck_system_users_user_role CHECK (user_role IN ('AIRLINE_OFFICER','ATC','MANAGER','SYSTEM'));
ALTER TABLE system_users ADD CONSTRAINT ck_system_users_is_active CHECK (is_active IN ('Y','N'));
-- an airline officer must belong to an airline; other roles must not
ALTER TABLE system_users ADD CONSTRAINT ck_system_users_airline CHECK (
  user_role = 'AIRLINE_OFFICER' OR airline_id IS NULL);
ALTER TABLE wake_separation_rules ADD CONSTRAINT ck_wake_rules_leader   CHECK (leader_category   IN ('H','M','L'));
ALTER TABLE wake_separation_rules ADD CONSTRAINT ck_wake_rules_follower CHECK (follower_category IN ('H','M','L'));
ALTER TABLE wake_separation_rules ADD CONSTRAINT ck_wake_rules_minutes  CHECK (min_separation_min BETWEEN 0 AND 10);
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_operation CHECK (operation_type IN ('DEP','ARR'));
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_status    CHECK (flight_status IN ('SCHEDULED','DEPARTED','DELAYED','CANCELLED'));
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_airports  CHECK (origin_airport_id <> dest_airport_id);
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_distance  CHECK (distance_mi > 0);
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_number    CHECK (flight_number > 0);
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_arrival   CHECK (sched_arr_time IS NULL OR sched_arr_time > sched_dep_time);
ALTER TABLE flight_schedules ADD CONSTRAINT ck_flight_schedules_cancel    CHECK (flight_status <> 'CANCELLED' OR actual_dep_time IS NULL);
ALTER TABLE slot_requests ADD CONSTRAINT ck_slot_requests_status CHECK (request_status IN ('PENDING','FLAGGED','APPROVED','REJECTED','CANCELLED'));
-- a rejected request must say why
ALTER TABLE slot_requests ADD CONSTRAINT ck_slot_requests_reason CHECK (request_status <> 'REJECTED' OR reject_reason IS NOT NULL);
ALTER TABLE runway_slots ADD CONSTRAINT ck_runway_slots_times    CHECK (slot_end > slot_start);
ALTER TABLE runway_slots ADD CONSTRAINT ck_runway_slots_override CHECK (override_flag IN ('Y','N'));
ALTER TABLE runway_slots ADD CONSTRAINT ck_runway_slots_status   CHECK (slot_status IN ('ACTIVE','CANCELLED'));
-- an override needs the controller who approved it
ALTER TABLE runway_slots ADD CONSTRAINT ck_runway_slots_approver CHECK (override_flag = 'N' OR approved_by IS NOT NULL);
ALTER TABLE gate_assignments ADD CONSTRAINT ck_gate_assignments_times  CHECK (assigned_to > assigned_from);
ALTER TABLE gate_assignments ADD CONSTRAINT ck_gate_assignments_status CHECK (assignment_status IN ('ACTIVE','RELEASED','CANCELLED'));
ALTER TABLE slot_audit_logs ADD CONSTRAINT ck_slot_audit_logs_event CHECK (event_type IN
  ('REQUEST_SUBMITTED','SLOT_APPROVED','SLOT_REJECTED','SLOT_OVERRIDE','SLOT_CANCELLED',
   'SLOT_RESCHEDULED','CONFLICT_BLOCKED','GATE_ASSIGNED','REQUEST_FLAGGED','DELAY_RECONCILED','SLOT_CHANGED'));

-- ===================== FOREIGN KEYS (delete rules) ===================
-- NO ACTION
ALTER TABLE aircraft_types ADD CONSTRAINT fk_aircraft_types_manufacturers
  FOREIGN KEY (manufacturer_id) REFERENCES manufacturers (manufacturer_id);
-- NO ACTION
ALTER TABLE aircraft ADD CONSTRAINT fk_aircraft_aircraft_types
  FOREIGN KEY (aircraft_type_id) REFERENCES aircraft_types (aircraft_type_id);
ALTER TABLE runways ADD CONSTRAINT fk_runways_airports
  FOREIGN KEY (airport_id) REFERENCES airports (airport_id) ON DELETE CASCADE;
ALTER TABLE gates ADD CONSTRAINT fk_gates_airports
  FOREIGN KEY (airport_id) REFERENCES airports (airport_id) ON DELETE CASCADE;
ALTER TABLE system_users ADD CONSTRAINT fk_system_users_airlines
  FOREIGN KEY (airline_id) REFERENCES airlines (airline_id) ON DELETE SET NULL;
-- NO ACTION
ALTER TABLE flight_schedules ADD CONSTRAINT fk_flight_schedules_airlines
  FOREIGN KEY (airline_id) REFERENCES airlines (airline_id);
ALTER TABLE flight_schedules ADD CONSTRAINT fk_flight_schedules_aircraft
  FOREIGN KEY (aircraft_id) REFERENCES aircraft (aircraft_id) ON DELETE SET NULL;
-- NO ACTION
ALTER TABLE flight_schedules ADD CONSTRAINT fk_flight_schedules_origin
  FOREIGN KEY (origin_airport_id) REFERENCES airports (airport_id);
-- NO ACTION
ALTER TABLE flight_schedules ADD CONSTRAINT fk_flight_schedules_dest
  FOREIGN KEY (dest_airport_id) REFERENCES airports (airport_id);
ALTER TABLE slot_requests ADD CONSTRAINT fk_slot_requests_flight_schedules
  FOREIGN KEY (flight_id) REFERENCES flight_schedules (flight_id) ON DELETE CASCADE;
ALTER TABLE slot_requests ADD CONSTRAINT fk_slot_requests_runways
  FOREIGN KEY (runway_id) REFERENCES runways (runway_id) ON DELETE SET NULL;
ALTER TABLE slot_requests ADD CONSTRAINT fk_slot_requests_system_users
  FOREIGN KEY (requested_by) REFERENCES system_users (user_id) ON DELETE SET NULL;
ALTER TABLE runway_slots ADD CONSTRAINT fk_runway_slots_slot_requests
  FOREIGN KEY (request_id) REFERENCES slot_requests (request_id) ON DELETE CASCADE;
-- NO ACTION
ALTER TABLE runway_slots ADD CONSTRAINT fk_runway_slots_runways
  FOREIGN KEY (runway_id) REFERENCES runways (runway_id);
ALTER TABLE runway_slots ADD CONSTRAINT fk_runway_slots_system_users
  FOREIGN KEY (approved_by) REFERENCES system_users (user_id) ON DELETE SET NULL;
ALTER TABLE gate_assignments ADD CONSTRAINT fk_gate_assignments_flight_schedules
  FOREIGN KEY (flight_id) REFERENCES flight_schedules (flight_id) ON DELETE CASCADE;
-- NO ACTION
ALTER TABLE gate_assignments ADD CONSTRAINT fk_gate_assignments_gates
  FOREIGN KEY (gate_id) REFERENCES gates (gate_id);
ALTER TABLE gate_assignments ADD CONSTRAINT fk_gate_assignments_system_users
  FOREIGN KEY (assigned_by) REFERENCES system_users (user_id) ON DELETE SET NULL;

-- ===================== Proof: status of every constraint =============
COLUMN constraint_name FORMAT A40
COLUMN table_name FORMAT A22
SELECT constraint_name, constraint_type, table_name, status, validated, delete_rule
  FROM user_constraints
 WHERE constraint_name NOT LIKE 'BIN$%'
 ORDER BY table_name, constraint_type, constraint_name;
-- Every constraint, including NOT NULL (nn_<table>_<column>), has a meaningful name.
