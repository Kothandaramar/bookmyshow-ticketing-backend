from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def test_mysql_schema_exists():
    sql = (ROOT / "sql" / "01_schema.sql").read_text(encoding="utf-8")
    assert "CREATE TABLE show_seat" in sql
    assert "UNIQUE KEY uq_booked_show_seat (show_id, seat_id)" in sql
    assert "CREATE TABLE payment_event" in sql


def test_show_query_is_index_friendly():
    sql = (ROOT / "sql" / "02_shows_on_date.sql").read_text(encoding="utf-8")
    assert "a.theatre_id = @theatre_id" in sql
    assert "s.show_start >= CAST(@show_date AS DATETIME)" in sql
    assert "ORDER BY s.show_start" in sql


def test_atomic_hold_scripts():
    hold = (ROOT / "redis" / "hold_seats.lua").read_text(encoding="utf-8")
    release = (ROOT / "redis" / "release_seats.lua").read_text(encoding="utf-8")
    assert "redis.call('EXISTS'" in hold
    assert "redis.call('DEL'" in release
