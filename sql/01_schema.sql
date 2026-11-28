-- BookMyShow ticketing schema for MySQL 8.0+
-- Run: mysql -u root -p < sql/01_schema.sql
CREATE DATABASE IF NOT EXISTS bookmyshow CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE bookmyshow;

CREATE TABLE city (
  city_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  city_name VARCHAR(100) NOT NULL,
  state_name VARCHAR(100) NOT NULL,
  PRIMARY KEY (city_id),
  UNIQUE KEY uq_city_name_state (city_name, state_name)
) ENGINE=InnoDB;

CREATE TABLE theatre (
  theatre_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  city_id BIGINT UNSIGNED NOT NULL,
  theatre_name VARCHAR(150) NOT NULL,
  address VARCHAR(300) NOT NULL,
  PRIMARY KEY (theatre_id),
  UNIQUE KEY uq_theatre_city_name (city_id, theatre_name),
  CONSTRAINT fk_theatre_city FOREIGN KEY (city_id) REFERENCES city(city_id)
) ENGINE=InnoDB;

CREATE TABLE auditorium (
  auditorium_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  theatre_id BIGINT UNSIGNED NOT NULL,
  auditorium_name VARCHAR(50) NOT NULL,
  capacity SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (auditorium_id),
  UNIQUE KEY uq_auditorium_theatre_name (theatre_id, auditorium_name),
  CONSTRAINT fk_auditorium_theatre FOREIGN KEY (theatre_id) REFERENCES theatre(theatre_id)
) ENGINE=InnoDB;

CREATE TABLE seat (
  seat_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  auditorium_id BIGINT UNSIGNED NOT NULL,
  row_name CHAR(3) NOT NULL,
  seat_number SMALLINT UNSIGNED NOT NULL,
  seat_category VARCHAR(30) NOT NULL,
  PRIMARY KEY (seat_id),
  UNIQUE KEY uq_auditorium_seat (auditorium_id, row_name, seat_number),
  CONSTRAINT fk_seat_auditorium FOREIGN KEY (auditorium_id) REFERENCES auditorium(auditorium_id)
) ENGINE=InnoDB;

CREATE TABLE movie (
  movie_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  title VARCHAR(200) NOT NULL,
  language VARCHAR(50) NOT NULL,
  duration_minutes SMALLINT UNSIGNED NOT NULL,
  certification VARCHAR(10) NOT NULL,
  PRIMARY KEY (movie_id),
  UNIQUE KEY uq_movie_title_language (title, language)
) ENGINE=InnoDB;

CREATE TABLE show_schedule (
  show_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  movie_id BIGINT UNSIGNED NOT NULL,
  auditorium_id BIGINT UNSIGNED NOT NULL,
  show_start DATETIME(6) NOT NULL,
  show_end DATETIME(6) NOT NULL,
  status ENUM('SCHEDULED','CANCELLED','COMPLETED') NOT NULL DEFAULT 'SCHEDULED',
  PRIMARY KEY (show_id),
  UNIQUE KEY uq_auditorium_start (auditorium_id, show_start),
  KEY idx_show_auditorium_start (auditorium_id, show_start),
  KEY idx_show_movie_start (movie_id, show_start),
  CONSTRAINT fk_show_movie FOREIGN KEY (movie_id) REFERENCES movie(movie_id),
  CONSTRAINT fk_show_auditorium FOREIGN KEY (auditorium_id) REFERENCES auditorium(auditorium_id),
  CONSTRAINT chk_show_time CHECK (show_end > show_start)
) ENGINE=InnoDB;

CREATE TABLE show_seat (
  show_id BIGINT UNSIGNED NOT NULL,
  seat_id BIGINT UNSIGNED NOT NULL,
  base_price_cents INT UNSIGNED NOT NULL,
  booking_status ENUM('AVAILABLE','HELD','BOOKED','BLOCKED') NOT NULL DEFAULT 'AVAILABLE',
  hold_token CHAR(36) NULL,
  held_by_user_id BIGINT UNSIGNED NULL,
  held_until DATETIME(6) NULL,
  version BIGINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (show_id, seat_id),
  UNIQUE KEY uq_show_hold_token (show_id, hold_token),
  KEY idx_show_status_until (show_id, booking_status, held_until),
  CONSTRAINT fk_showseat_show FOREIGN KEY (show_id) REFERENCES show_schedule(show_id),
  CONSTRAINT fk_showseat_seat FOREIGN KEY (seat_id) REFERENCES seat(seat_id),
  CONSTRAINT chk_hold_consistency CHECK (
    (booking_status='HELD' AND hold_token IS NOT NULL AND held_until IS NOT NULL)
    OR (booking_status!='HELD' AND hold_token IS NULL AND held_until IS NULL)
  )
) ENGINE=InnoDB;

CREATE TABLE app_user (
  user_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  email VARCHAR(255) NOT NULL,
  full_name VARCHAR(150) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (user_id),
  UNIQUE KEY uq_user_email (email)
) ENGINE=InnoDB;

CREATE TABLE booking (
  booking_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  show_id BIGINT UNSIGNED NOT NULL,
  hold_token CHAR(36) NOT NULL,
  status ENUM('PENDING','CONFIRMED','CANCELLED','EXPIRED') NOT NULL DEFAULT 'PENDING',
  amount_cents INT UNSIGNED NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  expires_at DATETIME(6) NULL,
  PRIMARY KEY (booking_id),
  UNIQUE KEY uq_booking_hold_token (hold_token),
  KEY idx_booking_user_created (user_id, created_at),
  KEY idx_booking_show_status (show_id, status),
  CONSTRAINT fk_booking_user FOREIGN KEY (user_id) REFERENCES app_user(user_id),
  CONSTRAINT fk_booking_show FOREIGN KEY (show_id) REFERENCES show_schedule(show_id)
) ENGINE=InnoDB;

CREATE TABLE booking_seat (
  booking_id BIGINT UNSIGNED NOT NULL,
  show_id BIGINT UNSIGNED NOT NULL,
  seat_id BIGINT UNSIGNED NOT NULL,
  price_cents INT UNSIGNED NOT NULL,
  PRIMARY KEY (booking_id, show_id, seat_id),
  UNIQUE KEY uq_booked_show_seat (show_id, seat_id),
  CONSTRAINT fk_bs_booking FOREIGN KEY (booking_id) REFERENCES booking(booking_id),
  CONSTRAINT fk_bs_showseat FOREIGN KEY (show_id, seat_id) REFERENCES show_seat(show_id, seat_id)
) ENGINE=InnoDB;

CREATE TABLE payment (
  payment_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  booking_id BIGINT UNSIGNED NOT NULL,
  provider VARCHAR(50) NOT NULL,
  provider_payment_id VARCHAR(150) NULL,
  amount_cents INT UNSIGNED NOT NULL,
  status ENUM('CREATED','SUCCEEDED','FAILED','REFUNDED') NOT NULL DEFAULT 'CREATED',
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (payment_id),
  UNIQUE KEY uq_payment_provider_ref (provider, provider_payment_id),
  CONSTRAINT fk_payment_booking FOREIGN KEY (booking_id) REFERENCES booking(booking_id)
) ENGINE=InnoDB;

CREATE TABLE payment_event (
  event_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  provider VARCHAR(50) NOT NULL,
  provider_event_id VARCHAR(150) NOT NULL,
  event_type VARCHAR(100) NOT NULL,
  payload_sha256 CHAR(64) NOT NULL,
  processed_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (event_id),
  UNIQUE KEY uq_provider_event (provider, provider_event_id)
) ENGINE=InnoDB;

-- Sample data
INSERT INTO city(city_name,state_name) VALUES ('Chennai','Tamil Nadu');
INSERT INTO theatre(city_id,theatre_name,address) VALUES (1,'PVR Ampa Mall','Nelson Manickam Road, Chennai');
INSERT INTO auditorium(theatre_id,auditorium_name,capacity) VALUES (1,'Screen 1',120);
INSERT INTO seat(auditorium_id,row_name,seat_number,seat_category)
SELECT 1,row_name,n,CASE WHEN row_name='A' THEN 'PREMIUM' ELSE 'REGULAR' END
FROM (SELECT 'A' row_name UNION SELECT 'B') r
JOIN (SELECT 1 n UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10) s;
INSERT INTO movie(title,language,duration_minutes,certification) VALUES ('Test Movie','Tamil',150,'UA');
INSERT INTO show_schedule(movie_id,auditorium_id,show_start,show_end)
VALUES (1,1,'2026-12-01 10:30:00.000000','2026-12-01 13:00:00.000000'),
       (1,1,'2026-12-01 14:30:00.000000','2026-12-01 17:00:00.000000');
INSERT INTO show_seat(show_id,seat_id,base_price_cents)
SELECT 1,seat_id,CASE WHEN seat_category='PREMIUM' THEN 30000 ELSE 24000 END FROM seat s;
INSERT INTO show_seat(show_id,seat_id,base_price_cents)
SELECT 2,seat_id,CASE WHEN seat_category='PREMIUM' THEN 30000 ELSE 24000 END FROM seat s;

INSERT INTO app_user(user_id,email,full_name)
SELECT 10000+n,CONCAT('load',n,'@example.com'),CONCAT('Load User ',n)
FROM (SELECT 0 n UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10 UNION SELECT 11 UNION SELECT 12 UNION SELECT 13 UNION SELECT 14 UNION SELECT 15 UNION SELECT 16 UNION SELECT 17 UNION SELECT 18 UNION SELECT 19 UNION SELECT 20) u;
