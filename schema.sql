-- Airline Booking System: schema
-- Run: psql -d airline -f schema.sql

DROP TABLE IF EXISTS ticket_audit, tickets, bookings, passengers, seats, flights, aircraft, airports CASCADE;
DROP FUNCTION IF EXISTS book_seat, cancel_ticket, check_seat_matches_flight, audit_ticket_changes CASCADE;

CREATE TABLE airports (
    airport_id  SERIAL PRIMARY KEY,
    iata_code   CHAR(3) NOT NULL UNIQUE,
    name        TEXT NOT NULL,
    city        TEXT NOT NULL,
    country     TEXT NOT NULL
);

CREATE TABLE aircraft (
    aircraft_id SERIAL PRIMARY KEY,
    model       TEXT NOT NULL,
    registration TEXT NOT NULL UNIQUE
);

CREATE TABLE seats (
    seat_id     SERIAL PRIMARY KEY,
    aircraft_id INT NOT NULL REFERENCES aircraft(aircraft_id),
    seat_number TEXT NOT NULL,                       -- e.g. '12A'
    class       TEXT NOT NULL CHECK (class IN ('economy', 'business')),
    UNIQUE (aircraft_id, seat_number)
);

CREATE TABLE flights (
    flight_id      SERIAL PRIMARY KEY,
    flight_number  TEXT NOT NULL,
    origin_id      INT NOT NULL REFERENCES airports(airport_id),
    destination_id INT NOT NULL REFERENCES airports(airport_id),
    aircraft_id    INT NOT NULL REFERENCES aircraft(aircraft_id),
    departure_time TIMESTAMPTZ NOT NULL,
    arrival_time   TIMESTAMPTZ NOT NULL,
    base_price     NUMERIC(10,2) NOT NULL CHECK (base_price > 0),
    status         TEXT NOT NULL DEFAULT 'scheduled'
                   CHECK (status IN ('scheduled', 'delayed', 'cancelled', 'departed')),
    CHECK (origin_id <> destination_id),
    CHECK (arrival_time > departure_time),
    UNIQUE (flight_number, departure_time)
);

CREATE TABLE passengers (
    passenger_id SERIAL PRIMARY KEY,
    first_name   TEXT NOT NULL,
    last_name    TEXT NOT NULL,
    email        TEXT NOT NULL UNIQUE,
    passport_no  TEXT NOT NULL UNIQUE
);

CREATE TABLE bookings (
    booking_id   SERIAL PRIMARY KEY,
    passenger_id INT NOT NULL REFERENCES passengers(passenger_id),
    booked_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    status       TEXT NOT NULL DEFAULT 'confirmed' CHECK (status IN ('confirmed', 'cancelled'))
);

CREATE TABLE tickets (
    ticket_id  SERIAL PRIMARY KEY,
    booking_id INT NOT NULL REFERENCES bookings(booking_id),
    flight_id  INT NOT NULL REFERENCES flights(flight_id),
    seat_id    INT NOT NULL REFERENCES seats(seat_id),
    price      NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    status     TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'cancelled'))
);

-- THE double-booking guard: a seat can only have one ACTIVE ticket per flight.
-- Cancelled tickets don't block the seat from being rebooked.
CREATE UNIQUE INDEX uq_active_seat_per_flight
    ON tickets (flight_id, seat_id) WHERE status = 'active';

CREATE INDEX idx_flights_route ON flights (origin_id, destination_id, departure_time);
CREATE INDEX idx_tickets_flight ON tickets (flight_id);

-- Trigger: the seat must belong to the aircraft assigned to the flight
CREATE FUNCTION check_seat_matches_flight() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM flights f
        JOIN seats s ON s.aircraft_id = f.aircraft_id
        WHERE f.flight_id = NEW.flight_id AND s.seat_id = NEW.seat_id
    ) THEN
        RAISE EXCEPTION 'Seat % does not exist on the aircraft for flight %', NEW.seat_id, NEW.flight_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_seat_matches_flight
    BEFORE INSERT ON tickets
    FOR EACH ROW EXECUTE FUNCTION check_seat_matches_flight();

-- Audit log: records every ticket insert/update
CREATE TABLE ticket_audit (
    audit_id   BIGSERIAL PRIMARY KEY,
    ticket_id  INT NOT NULL,
    action     TEXT NOT NULL,
    old_status TEXT,
    new_status TEXT,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE FUNCTION audit_ticket_changes() RETURNS trigger AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO ticket_audit (ticket_id, action, new_status)
        VALUES (NEW.ticket_id, 'INSERT', NEW.status);
    ELSIF TG_OP = 'UPDATE' AND OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO ticket_audit (ticket_id, action, old_status, new_status)
        VALUES (NEW.ticket_id, 'STATUS_CHANGE', OLD.status, NEW.status);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_tickets
    AFTER INSERT OR UPDATE ON tickets
    FOR EACH ROW EXECUTE FUNCTION audit_ticket_changes();

-- Booking function: creates booking + ticket atomically.
-- Price = base price, +60% for business class.
CREATE FUNCTION book_seat(p_passenger_id INT, p_flight_id INT, p_seat_number TEXT)
RETURNS INT AS $$
DECLARE
    v_seat_id    INT;
    v_class      TEXT;
    v_base       NUMERIC;
    v_status     TEXT;
    v_booking_id INT;
BEGIN
    -- Lock the flight row so concurrent bookings on the same flight queue up
    SELECT base_price, status INTO v_base, v_status
    FROM flights WHERE flight_id = p_flight_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Flight % not found', p_flight_id;
    END IF;
    IF v_status IN ('cancelled', 'departed') THEN
        RAISE EXCEPTION 'Flight % is %, cannot book', p_flight_id, v_status;
    END IF;

    SELECT s.seat_id, s.class INTO v_seat_id, v_class
    FROM seats s
    JOIN flights f ON f.aircraft_id = s.aircraft_id
    WHERE f.flight_id = p_flight_id AND s.seat_number = p_seat_number;

    IF v_seat_id IS NULL THEN
        RAISE EXCEPTION 'Seat % not found for flight %', p_seat_number, p_flight_id;
    END IF;

    INSERT INTO bookings (passenger_id) VALUES (p_passenger_id)
    RETURNING booking_id INTO v_booking_id;

    BEGIN
        INSERT INTO tickets (booking_id, flight_id, seat_id, price)
        VALUES (v_booking_id, p_flight_id, v_seat_id,
                CASE WHEN v_class = 'business' THEN v_base * 1.6 ELSE v_base END);
    EXCEPTION WHEN unique_violation THEN
        RAISE EXCEPTION 'Seat % on flight % is already taken', p_seat_number, p_flight_id;
    END;

    RETURN v_booking_id;
END;
$$ LANGUAGE plpgsql;

CREATE FUNCTION cancel_ticket(p_ticket_id INT) RETURNS VOID AS $$
BEGIN
    UPDATE tickets SET status = 'cancelled'
    WHERE ticket_id = p_ticket_id AND status = 'active';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active ticket % not found', p_ticket_id;
    END IF;
END;
$$ LANGUAGE plpgsql;
