-- Demo queries. Run after schema.sql and seed.sql

\echo '--- 1. Search flights EZE -> SCL on a given day ---'
SELECT f.flight_number, f.departure_time, f.base_price
FROM flights f
JOIN airports o ON o.airport_id = f.origin_id
JOIN airports d ON d.airport_id = f.destination_id
WHERE o.iata_code = 'EZE' AND d.iata_code = 'SCL'
  AND f.departure_time::date = '2027-01-10'
  AND f.status = 'scheduled';

\echo '--- 2. Available seats on flight 1 ---'
SELECT s.seat_number, s.class
FROM flights f
JOIN seats s ON s.aircraft_id = f.aircraft_id
LEFT JOIN tickets t ON t.seat_id = s.seat_id AND t.flight_id = f.flight_id AND t.status = 'active'
WHERE f.flight_id = 1 AND t.ticket_id IS NULL
ORDER BY s.seat_id;

\echo '--- 3. Occupancy per flight (CTE) ---'
WITH capacity AS (
    SELECT f.flight_id, COUNT(s.seat_id) AS total_seats
    FROM flights f JOIN seats s ON s.aircraft_id = f.aircraft_id
    GROUP BY f.flight_id
), sold AS (
    SELECT flight_id, COUNT(*) AS sold_seats
    FROM tickets WHERE status = 'active' GROUP BY flight_id
)
SELECT f.flight_number, f.departure_time::date AS date,
       COALESCE(sold.sold_seats, 0) AS sold,
       capacity.total_seats AS capacity,
       ROUND(100.0 * COALESCE(sold.sold_seats, 0) / capacity.total_seats, 1) AS occupancy_pct
FROM flights f
JOIN capacity USING (flight_id)
LEFT JOIN sold USING (flight_id)
ORDER BY occupancy_pct DESC;

\echo '--- 4. Revenue per route, ranked (window function) ---'
SELECT o.iata_code || ' -> ' || d.iata_code AS route,
       SUM(t.price) AS revenue,
       RANK() OVER (ORDER BY SUM(t.price) DESC) AS revenue_rank
FROM tickets t
JOIN flights f  ON f.flight_id = t.flight_id
JOIN airports o ON o.airport_id = f.origin_id
JOIN airports d ON d.airport_id = f.destination_id
WHERE t.status = 'active'
GROUP BY o.iata_code, d.iata_code;

\echo '--- 5. Top passengers by spend, with running total ---'
SELECT p.first_name || ' ' || p.last_name AS passenger,
       SUM(t.price) AS total_spent,
       SUM(SUM(t.price)) OVER (ORDER BY SUM(t.price) DESC) AS running_total
FROM passengers p
JOIN bookings b ON b.passenger_id = p.passenger_id
JOIN tickets t  ON t.booking_id = b.booking_id AND t.status = 'active'
GROUP BY p.passenger_id
ORDER BY total_spent DESC;

\echo '--- 6. DOUBLE-BOOKING DEMO: seat 1A on flight 1 is already taken ---'
\set ON_ERROR_STOP off
SELECT book_seat(2, 1, '1A');
\set ON_ERROR_STOP on

\echo '--- 7. Cancel a ticket, then rebook the same seat ---'
SELECT cancel_ticket(1);
SELECT book_seat(2, 1, '1A') AS new_booking_id;

\echo '--- 8. Audit log ---'
SELECT ticket_id, action, old_status, new_status
FROM ticket_audit
WHERE ticket_id = 1 OR action = 'STATUS_CHANGE'
ORDER BY audit_id;
