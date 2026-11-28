# BookMyShow Ticketing Backend

A MySQL/Redis reference implementation for seat-level booking concurrency. It includes the normalized schema, P2 show-list query, atomic Redis holds, timed database holds, idempotent payment webhook handling, and a k6 burst-load test.

## Start infrastructure

```powershell
cd "C:\Users\2097363\OneDrive - Cognizant\Desktop\AVN project\bookmyshow-ticketing-backend"
docker compose up -d
```

## Initialize MySQL

```powershell
mysql -h 127.0.0.1 -P 3306 -u root -proot < sql/01_schema.sql
```

## Run API

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python src/app.py
```

## Files

- `docs/schema.md` — entities, attributes, sample entries, normalization and locking explanation
- `docs/BookMyShow_Ticketing_Backend.pdf` — PDF submission document
- `sql/01_schema.sql` — directly executable MySQL schema and sample rows
- `sql/02_shows_on_date.sql` — P2 parameterized show listing query
- `sql/03_expire_holds.sql` — timed hold expiry worker
- `redis/*.lua` — atomic Redis hold/release scripts
- `src/app.py` — hold and idempotent webhook API
- `load-tests/k6.js` — burst/concurrency test

## P2 usage

Edit `@theatre_id` and `@show_date` at the top of `sql/02_shows_on_date.sql`, then run it:

```powershell
mysql -h 127.0.0.1 -u root -proot bookmyshow < sql/02_shows_on_date.sql
```

## Load test

Install k6, then run:

```powershell
k6 run load-tests/k6.js
```

The test sends a 30-second ramp and a 60-second 500–1000 arrival-rate burst for one popular show and reports 95th-percentile latency, failure rate, and server-side responses. Add the MySQL result check (`SUM(booking_status='BOOKED')`) and Redis key count after the test to prove no seat can be double held. In a real run, expect mostly `409` responses after a small number of `201` holds; HTTP 409 is expected competition, not a failed test.

## Tests

```powershell
python -m pytest -q
```

## AI tools

Created with GitHub Copilot in VS Code for schema design, SQL, Redis Lua, API, tests, and load-test scaffolding. The implementation should be reviewed and tuned against actual MySQL/Redis production data and service telemetry.
