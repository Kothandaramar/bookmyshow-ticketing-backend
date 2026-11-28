-- P2: all shows for one theatre and a calendar date
-- Set the two parameters before running this script.
SET @theatre_id = 1;
SET @show_date = '2026-12-01';

SELECT
  m.movie_id,
  m.title AS movie_title,
  m.language,
  m.certification,
  m.duration_minutes,
  a.auditorium_id,
  a.auditorium_name,
  s.show_id,
  DATE_FORMAT(s.show_start, '%H:%i') AS show_time,
  s.show_start,
  s.show_end,
  COUNT(CASE WHEN ss.booking_status = 'AVAILABLE' THEN 1 END) AS available_seats
FROM show_schedule AS s
JOIN movie AS m ON m.movie_id = s.movie_id
JOIN auditorium AS a ON a.auditorium_id = s.auditorium_id
LEFT JOIN show_seat AS ss ON ss.show_id = s.show_id
WHERE a.theatre_id = @theatre_id
  AND s.status = 'SCHEDULED'
  AND s.show_start >= CAST(@show_date AS DATETIME)
  AND s.show_start < DATE_ADD(CAST(@show_date AS DATETIME), INTERVAL 1 DAY)
GROUP BY m.movie_id,m.title,m.language,m.certification,m.duration_minutes,
         a.auditorium_id,a.auditorium_name,s.show_id,s.show_start,s.show_end
ORDER BY s.show_start,m.title,a.auditorium_name;
