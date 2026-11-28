import os
import uuid
from datetime import datetime, timedelta, timezone

import mysql.connector
import redis
from flask import Flask, jsonify, request

app = Flask(__name__)
redis_client = redis.Redis(host=os.getenv("REDIS_HOST", "localhost"), port=6379, db=0, decode_responses=True)


def db():
    return mysql.connector.connect(
        host=os.getenv("MYSQL_HOST", "localhost"), user=os.getenv("MYSQL_USER", "root"),
        password=os.getenv("MYSQL_PASSWORD", "root"), database="bookmyshow", autocommit=False,
    )


@app.post("/holds")
def hold_seats():
    body = request.get_json(force=True)
    show_id = int(body["show_id"])
    user_id = int(body["user_id"])
    seat_ids = [int(x) for x in body["seat_ids"]]
    if not seat_ids:
        return jsonify(error="seat_ids is required"), 400

    token = str(uuid.uuid4())
    ttl = int(os.getenv("HOLD_TTL_SECONDS", "300"))
    redis_keys = [f"hold:{show_id}:{seat_id}" for seat_id in seat_ids]
    with open("redis/hold_seats.lua", encoding="utf-8") as f:
        lua = f.read()
    if not redis_client.eval(lua, len(redis_keys), *redis_keys, token, ttl):
        return jsonify(error="one or more seats are unavailable"), 409

    conn = db()
    cur = conn.cursor()
    try:
        cur.execute("SET TRANSACTION ISOLATION LEVEL SERIALIZABLE")
        conn.start_transaction()
        placeholders = ",".join(["%s"] * len(seat_ids))
        cur.execute(
            f"SELECT seat_id, booking_status FROM show_seat WHERE show_id=%s AND seat_id IN ({placeholders}) FOR UPDATE",
            [show_id, *seat_ids],
        )
        rows = cur.fetchall()
        if len(rows) != len(seat_ids) or any(status != "AVAILABLE" for _, status in rows):
            conn.rollback()
            redis_client.eval(open("redis/release_seats.lua", encoding="utf-8").read(), len(redis_keys), *redis_keys, token)
            return jsonify(error="seat was lost to another holder"), 409

        held_until = datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(seconds=ttl)
        cur.execute(
            f"UPDATE show_seat SET booking_status='HELD', hold_token=%s, held_by_user_id=%s, held_until=%s, version=version+1 "
            f"WHERE show_id=%s AND seat_id IN ({placeholders}) AND booking_status='AVAILABLE'",
            [token, user_id, held_until, show_id, *seat_ids],
        )
        if cur.rowcount != len(seat_ids):
            raise RuntimeError("seat hold lost")

        cur.execute("SELECT COALESCE(SUM(base_price_cents),0) FROM show_seat WHERE show_id=%s AND seat_id IN (%s)" %
                    (show_id, placeholders), [*seat_ids])
        amount = cur.fetchone()[0]
        cur.execute("INSERT INTO booking(user_id,show_id,hold_token,status,amount_cents,expires_at) VALUES(%s,%s,%s,'PENDING',%s,%s)",
                    (user_id, show_id, token, amount, held_until))
        booking_id = cur.lastrowid
        cur.executemany("INSERT INTO booking_seat(booking_id,show_id,seat_id,price_cents) "
                        "SELECT %s,%s,seat_id,base_price_cents FROM show_seat WHERE show_id=%s AND seat_id=%s",
                        [(booking_id, show_id, show_id, seat_id) for seat_id in seat_ids])
        conn.commit()
        return jsonify(hold_token=token, booking_id=booking_id, expires_at=held_until.isoformat()), 201
    except Exception:
        conn.rollback()
        redis_client.eval(open("redis/release_seats.lua", encoding="utf-8").read(), len(redis_keys), *redis_keys, token)
        raise
    finally:
        cur.close()
        conn.close()


@app.post("/webhooks/payment")
def payment_webhook():
    body = request.get_json(force=True)
    provider = str(body["provider"])
    event_id = str(body["event_id"])
    event_type = str(body["event_type"])
    booking_id = int(body["booking_id"])
    import hashlib
    payload_hash = hashlib.sha256(request.data).hexdigest()

    conn = db()
    cur = conn.cursor()
    try:
        conn.start_transaction()
        cur.execute("SELECT event_id FROM payment_event WHERE provider=%s AND provider_event_id=%s FOR UPDATE", (provider, event_id))
        if cur.fetchone():
            conn.commit()
            return jsonify(status="duplicate", processed=False), 200

        cur.execute("INSERT INTO payment_event(provider,provider_event_id,event_type,payload_sha256) VALUES(%s,%s,%s,%s)",
                    (provider, event_id, event_type, payload_hash))
        if event_type == "payment.succeeded":
            cur.execute("UPDATE booking SET status='CONFIRMED' WHERE booking_id=%s AND status='PENDING'", (booking_id,))
            cur.execute("UPDATE show_seat ss JOIN booking_seat bs ON bs.show_id=ss.show_id AND bs.seat_id=ss.seat_id "
                        "SET ss.booking_status='BOOKED',ss.hold_token=NULL,ss.held_until=NULL,ss.held_by_user_id=NULL "
                        "WHERE bs.booking_id=%s", (booking_id,))
        elif event_type == "payment.failed":
            cur.execute("UPDATE booking SET status='CANCELLED' WHERE booking_id=%s AND status='PENDING'", (booking_id,))
        conn.commit()
        return jsonify(status="processed", processed=True), 200
    finally:
        cur.close()
        conn.close()


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
