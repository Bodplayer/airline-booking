# ✈️ Airline Booking System (PostgreSQL)

A small relational database for searching flights and booking seats, built to show off
real-world PostgreSQL features: constraints, partial unique indexes, triggers,
PL/pgSQL functions, transactions, CTEs, and window functions.

## Quick start

**With Docker**

```bash
docker compose up -d
psql -h localhost -U postgres -d airline -f queries.sql   # password: postgres
```

**With a local Postgres**

```bash
createdb airline
psql -d airline -f schema.sql
psql -d airline -f seed.sql
psql -d airline -f queries.sql
```

## Data model



!\[ER diagram](er-diagram.png)



```mermaid
erDiagram
    AIRPORTS ||--o{ FLIGHTS : "origin / destination"
    AIRCRAFT ||--o{ FLIGHTS : operates
    AIRCRAFT ||--o{ SEATS : has
    PASSENGERS ||--o{ BOOKINGS : makes
    BOOKINGS ||--o{ TICKETS : contains
    FLIGHTS ||--o{ TICKETS : "sold on"
    SEATS ||--o{ TICKETS : assigned
    TICKETS ||--o{ TICKET\_AUDIT : logged
```

## Interesting design decisions

**Double-booking is impossible at the database level.**
A *partial unique index* allows only one `active` ticket per `(flight\_id, seat\_id)`.
Cancelled tickets don't block the seat, so it can be rebooked:

```sql
CREATE UNIQUE INDEX uq\_active\_seat\_per\_flight
    ON tickets (flight\_id, seat\_id) WHERE status = 'active';
```

**Atomic booking.** `book\_seat(passenger\_id, flight\_id, seat\_number)` locks the flight row
(`SELECT ... FOR UPDATE`), validates the flight and seat, creates the booking and ticket in
one transaction, and applies business-class pricing (+60%).

**Data integrity via triggers.**

* A `BEFORE INSERT` trigger rejects seats that don't belong to the flight's aircraft.
* An `AFTER INSERT/UPDATE` trigger writes every ticket status change to `ticket\_audit`.

**Constraints everywhere.** `CHECK` constraints stop flights with identical origin and
destination, arrivals before departures, and negative prices.

## Example usage

```sql
SELECT book\_seat(2, 1, '1A');   -- passenger 2, flight 1, seat 1A
SELECT cancel\_ticket(1);
```

`queries.sql` includes: flight search, available seats, occupancy per flight (CTE),
revenue per route (`RANK()`), top spenders with running totals, a live double-booking
rejection, and the audit trail.

## Ideas to extend

* Multi-leg itineraries and connecting flights
* Dynamic pricing based on remaining seats
* A `holds` table for temporary seat reservations that expire
* Loyalty points calculated with triggers

