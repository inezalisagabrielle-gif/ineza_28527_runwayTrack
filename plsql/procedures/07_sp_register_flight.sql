-- =====================================================================
-- Student : INEZA Lisa Gabrielle   | Student ID : 28527   | INSY 8311 · AUCA
-- Project : Kigali Smart Airport - Runway Slot Scheduling and
--           Conflict Prevention System (INSY 8311, AUCA)
-- File    : plsql/procedures/07_sp_register_flight.sql
-- Purpose : Register a new flight (IN parameters, OUT new flight_id).
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_register_flight (
  p_carrier_code  IN  airlines.carrier_code%TYPE,
  p_flight_number IN  flight_schedules.flight_number%TYPE,
  p_tail_number   IN  aircraft.tail_number%TYPE,
  p_origin_faa    IN  airports.faa_code%TYPE,
  p_dest_faa      IN  airports.faa_code%TYPE,
  p_sched_dep     IN  flight_schedules.sched_dep_time%TYPE,
  p_distance_mi   IN  flight_schedules.distance_mi%TYPE,
  p_flight_id     OUT flight_schedules.flight_id%TYPE
) IS
  v_airline_id  airlines.airline_id%TYPE;
  v_aircraft_id aircraft.aircraft_id%TYPE;
  v_origin_id   airports.airport_id%TYPE;
  v_dest_id     airports.airport_id%TYPE;
  v_what        VARCHAR2(30);
BEGIN
  v_what := 'Airline ' || p_carrier_code;
  SELECT airline_id INTO v_airline_id FROM airlines WHERE carrier_code = UPPER(p_carrier_code);
  v_what := 'Airport ' || p_origin_faa;
  SELECT airport_id INTO v_origin_id FROM airports WHERE faa_code = UPPER(p_origin_faa);
  v_what := 'Airport ' || p_dest_faa;
  SELECT airport_id INTO v_dest_id FROM airports WHERE faa_code = UPPER(p_dest_faa);
  IF p_tail_number IS NOT NULL THEN
    v_what := 'Aircraft ' || p_tail_number;
    SELECT aircraft_id INTO v_aircraft_id FROM aircraft WHERE tail_number = UPPER(p_tail_number);
  END IF;

  INSERT INTO flight_schedules (airline_id, flight_number, aircraft_id, origin_airport_id,
                                dest_airport_id, sched_dep_time, distance_mi)
  VALUES (v_airline_id, p_flight_number, v_aircraft_id, v_origin_id, v_dest_id, p_sched_dep, p_distance_mi)
  RETURNING flight_id INTO p_flight_id;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_not_found, v_what || ' does not exist.');
  WHEN DUP_VAL_ON_INDEX THEN
    RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input,
      'Flight ' || p_carrier_code || p_flight_number || ' is already registered at that time.');
  WHEN OTHERS THEN
    IF SQLCODE = -2290 THEN   -- check constraint (e.g. origin = destination, distance <= 0)
      RAISE_APPLICATION_ERROR(pkg_runway_const.c_err_invalid_input, 'Invalid flight data: ' || SQLERRM);
    END IF;
    RAISE;
END sp_register_flight;
/
SHOW ERRORS
