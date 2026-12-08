-- Sample data. Run after schema.sql

INSERT INTO airports (iata_code, name, city, country) VALUES
 ('EZE', 'Ministro Pistarini International', 'Buenos Aires', 'Argentina'),
 ('SCL', 'Arturo Merino Benítez International', 'Santiago', 'Chile'),
 ('GRU', 'São Paulo/Guarulhos International', 'São Paulo', 'Brazil'),
 ('MAD', 'Adolfo Suárez Madrid-Barajas', 'Madrid', 'Spain'),
 ('JFK', 'John F. Kennedy International', 'New York', 'United States');

INSERT INTO aircraft (model, registration) VALUES
 ('Boeing 737-800', 'LV-ABC'),
 ('Airbus A320', 'LV-DEF'),
 ('Boeing 787-9', 'LV-GHI');

-- Seats: rows 1-2 business (A,B), rows 3-10 economy (A-D) for every aircraft
INSERT INTO seats (aircraft_id, seat_number, class)
SELECT a.aircraft_id,
       r.row_no || l.letter,
       CASE WHEN r.row_no <= 2 THEN 'business' ELSE 'economy' END
FROM aircraft a
CROSS JOIN generate_series(1, 10) AS r(row_no)
CROSS JOIN (VALUES ('A'), ('B'), ('C'), ('D')) AS l(letter)
WHERE r.row_no > 2 OR l.letter IN ('A', 'B');

INSERT INTO flights (flight_number, origin_id, destination_id, aircraft_id, departure_time, arrival_time, base_price) VALUES
 ('AR1300', 1, 2, 1, '2027-01-10 08:00-03', '2027-01-10 10:00-03', 180.00),
 ('AR1301', 2, 1, 1, '2027-01-12 14:00-03', '2027-01-12 16:00-03', 175.00),
 ('AR1140', 1, 3, 2, '2027-01-10 11:30-03', '2027-01-10 14:30-03', 220.00),
 ('AR1132', 3, 1, 2, '2027-01-15 09:00-03', '2027-01-15 12:00-03', 210.00),
 ('AR1100', 1, 4, 3, '2027-01-20 22:00-03', '2027-01-21 14:00+01', 850.00),
 ('AR1101', 4, 1, 3, '2027-01-28 13:00+01', '2027-01-28 22:00-03', 880.00),
 ('AR1300', 1, 2, 1, '2027-01-17 08:00-03', '2027-01-17 10:00-03', 185.00),
 ('AR1302', 1, 5, 3, '2027-02-01 21:00-03', '2027-02-02 06:00-05', 950.00);

INSERT INTO passengers (first_name, last_name, email, passport_no) VALUES
 ('Lucía',   'Fernández', 'lucia@example.com',  'AAA111111'),
 ('Mateo',   'Gómez',     'mateo@example.com',  'AAA222222'),
 ('Sofía',   'Rossi',     'sofia@example.com',  'AAA333333'),
 ('Joaquín', 'Pérez',     'joaquin@example.com','AAA444444'),
 ('Valentina','Silva',    'vale@example.com',   'AAA555555'),
 ('Tomás',   'Navarro',   'tomas@example.com',  'AAA666666');

-- Make some bookings through the booking function
SELECT book_seat(1, 1, '1A');
SELECT book_seat(2, 1, '5C');
SELECT book_seat(3, 1, '5D');
SELECT book_seat(4, 3, '3A');
SELECT book_seat(5, 3, '3B');
SELECT book_seat(1, 5, '1B');
SELECT book_seat(2, 5, '7A');
SELECT book_seat(3, 5, '7B');
SELECT book_seat(6, 5, '7C');
SELECT book_seat(6, 8, '2A');
