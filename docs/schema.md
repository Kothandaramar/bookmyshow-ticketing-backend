# BookMyShow: entities, schema, and concurrency

## Entity relationship summary

- **city**: city master. Attributes: `city_id`, `city_name`, `state_name`.
- **theatre**: theatre location. Attributes: `theatre_id`, `city_id`, `theatre_name`, `address`.
- **auditorium**: a screen inside a theatre. Attributes: `auditorium_id`, `theatre_id`, `auditorium_name`, `capacity`.
- **seat**: physical seat in an auditorium. Attributes: `seat_id`, `auditorium_id`, `row_name`, `seat_number`, `seat_category`.
- **movie**: movie information. Attributes: `movie_id`, `title`, `language`, `duration_minutes`, `certification`.
- **show_schedule**: one movie screening. Attributes: `show_id`, `movie_id`, `auditorium_id`, `show_start`, `show_end`, `status`.
- **show_seat**: immutable seat inventory for a specific show plus lock/booking state. Attributes: `show_id`, `seat_id`, `base_price_cents`, `booking_status`, `hold_token`, `held_by_user_id`, `held_until`, `version`.
- **app_user**: customer. Attributes: `user_id`, `email`, `full_name`, `created_at`.
- **booking**: booking attempt/order. Attributes: `booking_id`, `user_id`, `show_id`, `hold_token`, `status`, `amount_cents`, `created_at`, `expires_at`.
- **booking_seat**: seats purchased by a booking. Attributes: `booking_id`, `show_id`, `seat_id`, `price_cents`.
- **payment**: provider payment aggregate. Attributes: `payment_id`, `booking_id`, `provider`, `provider_payment_id`, `amount_cents`, `status`, timestamps.
- **payment_event**: immutable provider webhook deduplication record.

## Normalization

All tables are in 1NF (atomic columns, no repeating groups). Foreign-key attributes live in child entities, and non-key data is not duplicated across booking and seat tables. `show_seat` is an associative inventory entity whose key is `(show_id, seat_id)`; it has no partial-key dependencies. Candidate keys determine all remaining attributes, and no transitive dependencies exist, so the design is in 3NF and BCNF. `booking_seat` intentionally duplicates `show_id` from its composite key to enforce its unique booked-seat invariant and is also constrained by the `(show_id, seat_id)` foreign key.

## Concurrent hold strategy

1. Redis Lua checks all requested keys with `EXISTS`, then creates them together with `SET NX EX`; partial acquisition is prevented by the all-or-nothing Lua script.
2. The application starts a MySQL `SERIALIZABLE` transaction and locks the matching `show_seat` rows with `SELECT ... FOR UPDATE`.
3. It changes each row to `HELD` only when every row is `AVAILABLE`, records `hold_token` and `held_until`, and inserts booking data.
4. Redis TTL and MySQL `held_until` are two independent safeguards. An expiry worker runs `sql/03_expire_holds.sql`, and Redis `EXISTS` naturally removes expired keys.
5. Confirmation transitions each seat to `BOOKED`. `booking_seat(show_id, seat_id)` is unique, preventing any double booking even if Redis is unavailable or stale.

## Idempotent webhooks

`payment_event(provider, provider_event_id)` is unique. The handler inserts the event and performs the state transition in one MySQL transaction. Replayed events hit the unique record and return without a second transition. Hashing the raw payload provides an audit/detect-replay signal. The provider event ID—not the application booking ID—is the idempotency key.

## Index plan and scale choices

- Theatre/date lookup: `show_schedule(auditorium_id, show_start)` and the auditorium/theatre foreign-key structure avoid full-table scans.
- Seat conflict lookup: primary key `(show_id, seat_id)` and unique booking-seat key.
- Hold expiry: `show_seat(show_id, booking_status, held_until)`.
- User history: `booking(user_id, created_at)`.
- At scale, Redis is the fast lock; MySQL remains the durable source of truth. A queue can accept bursts and assign holds asynchronously, while API admission control and backpressure protect downstream capacity.

## Sample entries

The schema script inserts Chennai/PVR, one auditorium, 20 seats, one Tamil movie, and two shows on 2026-12-01.
