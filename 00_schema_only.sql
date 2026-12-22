-- Full table definitions only (copied from 01_railway_build.sql), for reference.
-- Do not run this on the existing database.
CREATE DATABASE railway_ticket_db CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE railway_ticket_db;

CREATE TABLE station (
  station_code CHAR(3) PRIMARY KEY,
  station_name VARCHAR(60) NOT NULL UNIQUE,
  km_from_origin SMALLINT UNSIGNED NOT NULL        -- illustrative distance along one line
);
CREATE TABLE seat_class (
  class_code CHAR(1) PRIMARY KEY,
  class_name VARCHAR(20) NOT NULL UNIQUE,
  price_per_km DECIMAL(5,2) NOT NULL CHECK (price_per_km > 0)
);
CREATE TABLE train (
  train_id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  train_code VARCHAR(8) NOT NULL UNIQUE,
  direction ENUM('DOWN','UP') NOT NULL
);
CREATE TABLE train_stop (
  train_id SMALLINT UNSIGNED NOT NULL,
  stop_seq TINYINT NOT NULL,
  station_code CHAR(3) NOT NULL,
  depart_time TIME NOT NULL,
  PRIMARY KEY (train_id, stop_seq),
  UNIQUE KEY uq_train_station (train_id, station_code),
  CONSTRAINT chk_seq CHECK (stop_seq BETWEEN 1 AND 64),
  FOREIGN KEY (train_id) REFERENCES train(train_id),
  FOREIGN KEY (station_code) REFERENCES station(station_code)
);
CREATE TABLE carriage (
  carriage_id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  train_id SMALLINT UNSIGNED NOT NULL,
  carriage_no TINYINT UNSIGNED NOT NULL,
  class_code CHAR(1) NOT NULL,
  UNIQUE KEY uq_carriage (train_id, carriage_no),
  FOREIGN KEY (train_id) REFERENCES train(train_id),
  FOREIGN KEY (class_code) REFERENCES seat_class(class_code)
);
CREATE TABLE seat (
  seat_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  carriage_id SMALLINT UNSIGNED NOT NULL,
  seat_label VARCHAR(4) NOT NULL,
  UNIQUE KEY uq_seat (carriage_id, seat_label),
  FOREIGN KEY (carriage_id) REFERENCES carriage(carriage_id)
);
CREATE TABLE trip (
  trip_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  train_id SMALLINT UNSIGNED NOT NULL,
  service_date DATE NOT NULL,
  status ENUM('OPEN','CLOSED') NOT NULL DEFAULT 'OPEN',
  UNIQUE KEY uq_trip (train_id, service_date),
  FOREIGN KEY (train_id) REFERENCES train(train_id)
);
CREATE TABLE passenger (
  passenger_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  full_name VARCHAR(80) NOT NULL,
  id_hash CHAR(64) NOT NULL UNIQUE,                 -- SHA-256, never the ID number itself
  phone VARCHAR(20) NOT NULL
);
-- one row for every seat on every trip; bit i-1 of the mask = segment i is sold
CREATE TABLE seat_inventory (
  trip_id INT UNSIGNED NOT NULL,
  class_code CHAR(1) NOT NULL,                      -- copied from carriage on purpose
  seat_id INT UNSIGNED NOT NULL,
  occupied_mask BIGINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (trip_id, class_code, seat_id),
  UNIQUE KEY uq_trip_seat (trip_id, seat_id),
  FOREIGN KEY (trip_id) REFERENCES trip(trip_id),
  FOREIGN KEY (seat_id) REFERENCES seat(seat_id),
  FOREIGN KEY (class_code) REFERENCES seat_class(class_code)
);
CREATE TABLE ticket (
  ticket_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id INT UNSIGNED NOT NULL,
  seat_id INT UNSIGNED NOT NULL,
  passenger_id INT UNSIGNED NOT NULL,
  from_seq TINYINT NOT NULL,
  to_seq TINYINT NOT NULL,
  segment_mask BIGINT UNSIGNED GENERATED ALWAYS AS
      (((1 << (to_seq - from_seq)) - 1) << (from_seq - 1)) STORED,
  price DECIMAL(8,2) NOT NULL CHECK (price > 0),
  channel ENUM('APP','WEB','COUNTER') NOT NULL,
  status ENUM('PAID','REFUNDED') NOT NULL DEFAULT 'PAID',
  sold_at DATETIME NOT NULL,
  CONSTRAINT chk_direction CHECK (from_seq >= 1 AND from_seq < to_seq),
  KEY idx_trip_passenger (trip_id, passenger_id),
  FOREIGN KEY (trip_id, seat_id) REFERENCES seat_inventory(trip_id, seat_id),
  FOREIGN KEY (passenger_id) REFERENCES passenger(passenger_id)
);
CREATE TABLE refund (
  ticket_id INT UNSIGNED PRIMARY KEY,
  fee DECIMAL(8,2) NOT NULL CHECK (fee >= 0),
  amount_returned DECIMAL(8,2) NOT NULL CHECK (amount_returned >= 0),
  refunded_at DATETIME NOT NULL,
  FOREIGN KEY (ticket_id) REFERENCES ticket(ticket_id)
);
CREATE TABLE ticket_log (
  log_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ticket_id INT UNSIGNED NOT NULL,
  action VARCHAR(10) NOT NULL,
  occupied_after BIGINT UNSIGNED NOT NULL,
  logged_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (ticket_id) REFERENCES ticket(ticket_id)
);
