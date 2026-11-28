-- Worker transaction: releases expired database holds, atomically.
START TRANSACTION;
UPDATE show_seat
SET booking_status='AVAILABLE', hold_token=NULL, held_by_user_id=NULL,
    held_until=NULL, version=version+1
WHERE booking_status='HELD' AND held_until <= UTC_TIMESTAMP(6);

UPDATE booking
SET status='EXPIRED'
WHERE status='PENDING' AND expires_at <= UTC_TIMESTAMP(6);
COMMIT;

-- Recommended indexes (all included in 01_schema.sql):
-- show_schedule(auditorium_id, show_start)
-- show_seat(show_id, booking_status, held_until)
-- booking(hold_token)
-- booking_seat(show_id, seat_id)
