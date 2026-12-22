-- =====================================================================
-- High-speed railway ticketing database with segment-based seat sales
-- Database Systems course project, MySQL 8.0. All data is synthetic.
-- =====================================================================
DROP DATABASE IF EXISTS railway_ticket_db;
CREATE DATABASE railway_ticket_db CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE railway_ticket_db;
SET SESSION cte_max_recursion_depth = 100000;
SET @old_safe := @@SQL_SAFE_UPDATES;
SET SQL_SAFE_UPDATES = 0;   -- bulk updates below

-- ---------------- TABLES ----------------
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

-- ---------------- SAMPLE DATA (deterministic) ----------------
CREATE TABLE seq (n INT UNSIGNED PRIMARY KEY);
INSERT INTO seq WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n < 60000) SELECT n FROM s;

INSERT INTO station VALUES
('BJN','Beijing South',0),('TJS','Tianjin South',122),('JNW','Jinan West',406),('TAN','Taian',465),
('QFE','Qufu East',535),('XZE','Xuzhou East',692),('BBS','Bengbu South',848),('NJS','Nanjing South',1023),
('CZN','Changzhou North',1160),('WXE','Wuxi East',1210),('SZN','Suzhou North',1237),('SHQ','Shanghai Hongqiao',1318);
INSERT INTO seat_class VALUES ('B','Business',1.40),('F','First',0.75),('S','Second',0.45);

-- 20 trains: ten in each direction; later trains call at fewer stations
INSERT INTO train (train_code, direction)
SELECT CONCAT('M', 100 + n), IF(n % 2, 'DOWN', 'UP') FROM seq WHERE n <= 20 ORDER BY n;
INSERT INTO train_stop (train_id, stop_seq, station_code, depart_time)
SELECT train_id,
       ROW_NUMBER() OVER (PARTITION BY train_id ORDER BY pos),
       station_code,
       SEC_TO_TIME(6*3600 + (train_id-1)*2400 + ROUND(pos * 14 / 60) * 60)
FROM (
  SELECT t.train_id, s.station_code,
         IF(t.direction = 'DOWN', s.km_from_origin, 1318 - s.km_from_origin) AS pos
  FROM train t CROSS JOIN station s
  WHERE s.station_code IN ('BJN','JNW','NJS','SHQ')      -- every train stops here
     OR CRC32(CONCAT(t.train_id, s.station_code)) % 10 < 10 - t.train_id DIV 3
) x;

INSERT INTO carriage (train_id, carriage_no, class_code)
SELECT t.train_id, c.n, ELT(c.n, 'B','F','S','S','S','S')
FROM train t JOIN seq c ON c.n <= 6 ORDER BY t.train_id, c.n;
-- 20 business, 40 first and 4 x 60 second class seats = 300 per train
INSERT INTO seat (carriage_id, seat_label)
SELECT c.carriage_id, CONCAT(LPAD((s.n-1) DIV 4 + 1, 2, '0'), ELT((s.n-1) % 4 + 1, 'A','C','D','F'))
FROM carriage c JOIN seq s ON s.n <= CASE c.class_code WHEN 'B' THEN 20 WHEN 'F' THEN 40 ELSE 60 END
ORDER BY c.carriage_id, s.n;

-- 30 days of service, 8 December 2026 to 6 January 2027
INSERT INTO trip (train_id, service_date)
SELECT t.train_id, DATE_ADD('2026-12-08', INTERVAL d.n - 1 DAY)
FROM train t JOIN seq d ON d.n <= 30 ORDER BY d.n, t.train_id;

INSERT INTO passenger (full_name, id_hash, phone)
SELECT CONCAT('Passenger ', LPAD(n,5,'0')), SHA2(CONCAT('SYNTHETIC-ID-', n), 256),
       CONCAT('150', LPAD(n * 7919 % 100000000, 8, '0'))
FROM seq WHERE n <= 50000 ORDER BY n;

INSERT INTO seat_inventory (trip_id, class_code, seat_id)
SELECT tr.trip_id, c.class_code, s.seat_id
FROM trip tr
JOIN carriage c ON c.train_id = tr.train_id
JOIN seat s ON s.carriage_id = c.carriage_id
ORDER BY tr.trip_id, c.class_code, s.seat_id;

-- Journeys: each seat-trip is cut at two stops, giving up to three
-- journeys that cannot overlap; about 60% of the pieces are sold.
CREATE TABLE stop_count (train_id SMALLINT UNSIGNED PRIMARY KEY, n TINYINT NOT NULL);
INSERT INTO stop_count SELECT train_id, MAX(stop_seq) FROM train_stop GROUP BY train_id;

CREATE TABLE cut_point AS
SELECT i.trip_id, i.seat_id, i.class_code, tr.train_id, k.n AS last_seq,
       2 + CRC32(CONCAT('a', i.trip_id, '-', i.seat_id)) % (k.n - 2) AS c1,
       CRC32(CONCAT('b', i.trip_id, '-', i.seat_id)) AS h
FROM seat_inventory i
JOIN trip tr ON tr.trip_id = i.trip_id
JOIN stop_count k ON k.train_id = tr.train_id;

CREATE TABLE journey AS
WITH c AS (SELECT *, c1 + 1 + h % (last_seq - c1) AS c2 FROM cut_point),
p AS (
  SELECT trip_id, seat_id, class_code, train_id, 1 AS from_seq, c1 AS to_seq FROM c
  UNION ALL SELECT trip_id, seat_id, class_code, train_id, c1, c2 FROM c WHERE c2 > c1
  UNION ALL SELECT trip_id, seat_id, class_code, train_id, c2, last_seq FROM c WHERE last_seq > c2
)
SELECT p.*, CRC32(CONCAT('s', trip_id, '-', seat_id, '-', from_seq)) AS h
FROM p WHERE CRC32(CONCAT('s', trip_id, '-', seat_id, '-', from_seq)) % 100 < 60;

-- passenger numbers are distinct within a trip, so nobody travels twice at once
INSERT INTO ticket (trip_id, seat_id, passenger_id, from_seq, to_seq, price, channel, status, sold_at)
SELECT j.trip_id, j.seat_id,
       1 + (j.trip_id * 977 + ROW_NUMBER() OVER (PARTITION BY j.trip_id ORDER BY j.seat_id, j.from_seq)) % 50000,
       j.from_seq, j.to_seq,
       ROUND(ABS(CAST(sb.km_from_origin AS SIGNED) - CAST(sa.km_from_origin AS SIGNED)) * sc.price_per_km, 1),
       ELT(1 + j.h % 10, 'APP','APP','APP','APP','APP','APP','WEB','WEB','WEB','COUNTER'),
       IF(j.h DIV 1000 % 100 < 4, 'REFUNDED', 'PAID'),
       TIMESTAMP('2026-11-01') + INTERVAL (j.h % (36 * 86400)) SECOND AS sold_at
FROM journey j
JOIN train_stop a ON a.train_id = j.train_id AND a.stop_seq = j.from_seq
JOIN train_stop b ON b.train_id = j.train_id AND b.stop_seq = j.to_seq
JOIN station sa ON sa.station_code = a.station_code
JOIN station sb ON sb.station_code = b.station_code
JOIN seat_class sc ON sc.class_code = j.class_code
ORDER BY sold_at, j.trip_id, j.seat_id, j.from_seq;
DROP TABLE journey, cut_point, stop_count, seq;
ALTER TABLE ticket AUTO_INCREMENT = 1;   -- continue directly after the last loaded ticket

INSERT INTO refund
SELECT ticket_id, ROUND(price * 0.05, 2), price - ROUND(price * 0.05, 2), sold_at + INTERVAL 1 DAY
FROM ticket WHERE status = 'REFUNDED';

UPDATE seat_inventory i
JOIN (SELECT trip_id, seat_id, BIT_OR(segment_mask) AS m FROM ticket
      WHERE status = 'PAID' GROUP BY trip_id, seat_id) x
  ON x.trip_id = i.trip_id AND x.seat_id = i.seat_id
SET i.occupied_mask = x.m;

-- ---------------- VIEWS ----------------
CREATE VIEW v_ticket_detail AS
SELECT t.ticket_id, tr.train_code, p.service_date, sa.station_name AS from_station,
       sb.station_name AS to_station, c.carriage_no, s.seat_label,
       p2.full_name AS passenger, t.price, t.status,
       LPAD(BIN(t.segment_mask), 11, '0') AS segment_bits, t.trip_id, t.seat_id
FROM ticket t
JOIN trip p ON p.trip_id = t.trip_id
JOIN train tr ON tr.train_id = p.train_id
JOIN train_stop a ON a.train_id = p.train_id AND a.stop_seq = t.from_seq
JOIN train_stop b ON b.train_id = p.train_id AND b.stop_seq = t.to_seq
JOIN station sa ON sa.station_code = a.station_code
JOIN station sb ON sb.station_code = b.station_code
JOIN seat s ON s.seat_id = t.seat_id
JOIN carriage c ON c.carriage_id = s.carriage_id
JOIN passenger p2 ON p2.passenger_id = t.passenger_id;

CREATE VIEW v_segment_load AS
SELECT i.trip_id, a.stop_seq AS segment_no,
       sa.station_name AS from_station, sb.station_name AS to_station,
       COUNT(*) AS seats,
       SUM((i.occupied_mask >> (a.stop_seq - 1)) & 1) AS sold,
       ROUND(100 * SUM((i.occupied_mask >> (a.stop_seq - 1)) & 1) / COUNT(*), 1) AS load_percent
FROM seat_inventory i
JOIN trip p ON p.trip_id = i.trip_id
JOIN train_stop a ON a.train_id = p.train_id
JOIN train_stop b ON b.train_id = p.train_id AND b.stop_seq = a.stop_seq + 1
JOIN station sa ON sa.station_code = a.station_code
JOIN station sb ON sb.station_code = b.station_code
GROUP BY i.trip_id, a.stop_seq, sa.station_name, sb.station_name;

-- ---------------- FUNCTION, TRIGGERS, PROCEDURES ----------------
DELIMITER $$
CREATE FUNCTION fn_mask(p_from TINYINT, p_to TINYINT) RETURNS BIGINT UNSIGNED
DETERMINISTIC NO SQL
  RETURN ((1 << (p_to - p_from)) - 1) << (p_from - 1)$$

CREATE TRIGGER trg_ticket_bi BEFORE INSERT ON ticket FOR EACH ROW
BEGIN
  DECLARE v_mask BIGINT UNSIGNED DEFAULT NULL;
  IF (SELECT COUNT(*) FROM trip p JOIN train_stop s ON s.train_id = p.train_id
       WHERE p.trip_id = NEW.trip_id AND s.stop_seq IN (NEW.from_seq, NEW.to_seq)) <> 2 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Journey does not match the stops of this train';
  END IF;
  -- lock the seat, then refuse any overlap with a sold segment
  SET v_mask = (SELECT occupied_mask FROM seat_inventory
                 WHERE trip_id = NEW.trip_id AND seat_id = NEW.seat_id FOR UPDATE);
  IF v_mask IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This seat does not belong to this trip';
  END IF;
  IF v_mask & fn_mask(NEW.from_seq, NEW.to_seq) <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Seat already sold for part of this journey';
  END IF;
END$$

CREATE TRIGGER trg_ticket_ai AFTER INSERT ON ticket FOR EACH ROW
BEGIN
  IF NEW.status = 'PAID' THEN
    UPDATE seat_inventory SET occupied_mask = occupied_mask | NEW.segment_mask
     WHERE trip_id = NEW.trip_id AND seat_id = NEW.seat_id;
    INSERT INTO ticket_log (ticket_id, action, occupied_after)
    SELECT NEW.ticket_id, 'SALE', occupied_mask FROM seat_inventory
     WHERE trip_id = NEW.trip_id AND seat_id = NEW.seat_id;
  END IF;
END$$

CREATE TRIGGER trg_ticket_bu BEFORE UPDATE ON ticket FOR EACH ROW
BEGIN
  IF NEW.trip_id <> OLD.trip_id OR NEW.seat_id <> OLD.seat_id
     OR NEW.from_seq <> OLD.from_seq OR NEW.to_seq <> OLD.to_seq THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A sold journey cannot be edited: refund it and buy again';
  END IF;
  IF OLD.status = 'REFUNDED' AND NEW.status <> 'REFUNDED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A refunded ticket cannot be reactivated';
  END IF;
END$$

CREATE TRIGGER trg_ticket_au AFTER UPDATE ON ticket FOR EACH ROW
BEGIN
  IF OLD.status = 'PAID' AND NEW.status = 'REFUNDED' THEN
    UPDATE seat_inventory SET occupied_mask = occupied_mask & ~OLD.segment_mask
     WHERE trip_id = OLD.trip_id AND seat_id = OLD.seat_id;
    INSERT INTO ticket_log (ticket_id, action, occupied_after)
    SELECT OLD.ticket_id, 'REFUND', occupied_mask FROM seat_inventory
     WHERE trip_id = OLD.trip_id AND seat_id = OLD.seat_id;
  END IF;
END$$

CREATE TRIGGER trg_ticket_bd BEFORE DELETE ON ticket FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tickets are never deleted: refund them instead'$$

CREATE PROCEDURE sp_sell(IN p_passenger INT UNSIGNED, IN p_trip INT UNSIGNED,
                         IN p_from CHAR(3), IN p_to CHAR(3), IN p_class CHAR(1),
                         IN p_channel VARCHAR(7), OUT p_ticket INT UNSIGNED)
BEGIN
  DECLARE v_train, v_from, v_to, v_seat, v_found INT DEFAULT NULL;
  DECLARE v_mask BIGINT UNSIGNED;
  DECLARE v_price DECIMAL(8,2);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET v_train = (SELECT train_id FROM trip WHERE trip_id = p_trip AND status = 'OPEN');
  IF v_train IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Trip is not open for sale';
  END IF;
  SET v_from = (SELECT stop_seq FROM train_stop WHERE train_id = v_train AND station_code = p_from);
  SET v_to   = (SELECT stop_seq FROM train_stop WHERE train_id = v_train AND station_code = p_to);
  IF v_from IS NULL OR v_to IS NULL OR v_from >= v_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This train does not run between these stations in this order';
  END IF;
  -- one traveller, one place at a time: serialise purchases per passenger
  SET v_found = (SELECT passenger_id FROM passenger WHERE passenger_id = p_passenger FOR UPDATE);
  IF v_found IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown passenger';
  END IF;
  IF EXISTS (SELECT 1 FROM ticket WHERE trip_id = p_trip AND passenger_id = p_passenger
              AND status = 'PAID' AND from_seq < v_to AND to_seq > v_from) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Passenger already holds an overlapping ticket on this trip';
  END IF;

  SET v_mask = fn_mask(v_from, v_to);
  -- first free seat; seats locked by other buyers are skipped, not waited for
  SET v_seat = (SELECT seat_id FROM seat_inventory FORCE INDEX (PRIMARY)
                 WHERE trip_id = p_trip AND class_code = p_class
                   AND occupied_mask & v_mask = 0
                 ORDER BY seat_id LIMIT 1
                 FOR UPDATE SKIP LOCKED);
  IF v_seat IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No seat available for this journey';
  END IF;

  SET v_price = (SELECT ROUND(ABS(CAST(b.km_from_origin AS SIGNED) - CAST(a.km_from_origin AS SIGNED))
                              * c.price_per_km, 1)
                   FROM station a, station b, seat_class c
                  WHERE a.station_code = p_from AND b.station_code = p_to AND c.class_code = p_class);
  INSERT INTO ticket (trip_id, seat_id, passenger_id, from_seq, to_seq, price, channel, sold_at)
  VALUES (p_trip, v_seat, p_passenger, v_from, v_to, v_price, p_channel, NOW());
  SET p_ticket = LAST_INSERT_ID();
  COMMIT;
END$$

CREATE PROCEDURE sp_refund(IN p_ticket INT UNSIGNED)
BEGIN
  DECLARE v_status VARCHAR(10) DEFAULT NULL;
  DECLARE v_price, v_fee DECIMAL(8,2);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT status, price INTO v_status, v_price FROM ticket WHERE ticket_id = p_ticket FOR UPDATE;
  IF v_status IS NULL OR v_status <> 'PAID' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a paid ticket can be refunded';
  END IF;
  SET v_fee = ROUND(v_price * 0.05, 2);
  UPDATE ticket SET status = 'REFUNDED' WHERE ticket_id = p_ticket;
  INSERT INTO refund VALUES (p_ticket, v_fee, v_price - v_fee, NOW());
  COMMIT;
END$$

CREATE PROCEDURE sp_open_trip(IN p_train_code VARCHAR(8), IN p_date DATE, OUT p_trip INT UNSIGNED)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  INSERT INTO trip (train_id, service_date)
  VALUES ((SELECT train_id FROM train WHERE train_code = p_train_code), p_date);
  SET p_trip = LAST_INSERT_ID();
  INSERT INTO seat_inventory (trip_id, class_code, seat_id)
  SELECT p_trip, c.class_code, s.seat_id
  FROM trip t JOIN carriage c ON c.train_id = t.train_id
  JOIN seat s ON s.carriage_id = c.carriage_id
  WHERE t.trip_id = p_trip;
  COMMIT;
END$$

-- extra guards on seat_inventory and refund (same as 06_integrity_guards.sql)
CREATE TRIGGER trg_inventory_bi BEFORE INSERT ON seat_inventory FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM trip t
                   JOIN carriage c ON c.train_id = t.train_id
                   JOIN seat s ON s.carriage_id = c.carriage_id
                  WHERE t.trip_id = NEW.trip_id AND s.seat_id = NEW.seat_id
                    AND c.class_code = NEW.class_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Seat or class does not match the train of this trip';
  END IF;
END$$

CREATE TRIGGER trg_inventory_bu BEFORE UPDATE ON seat_inventory FOR EACH ROW
BEGIN
  IF NEW.trip_id <> OLD.trip_id OR NEW.seat_id <> OLD.seat_id
     OR NEW.class_code <> OLD.class_code THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only the occupation mask of an inventory row may change';
  END IF;
END$$

CREATE TRIGGER trg_refund_bi BEFORE INSERT ON refund FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ticket
                  WHERE ticket_id = NEW.ticket_id AND status = 'REFUNDED'
                    AND price = NEW.fee + NEW.amount_returned) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Refund must match a refunded ticket and its price';
  END IF;
END$$

CREATE TRIGGER trg_refund_bu BEFORE UPDATE ON refund FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Refund records are never edited';
END$$
DELIMITER ;

SET SQL_SAFE_UPDATES = @old_safe;
ANALYZE TABLE station, train_stop, seat, trip, passenger, seat_inventory, ticket;

-- ---------------- INTEGRITY AUDIT ----------------
-- both counts must be 0: no double-sold segment, every mask matches its tickets
SELECT SUM(x.segments_sum <> x.segments_or) AS double_sold_seats,
       SUM(x.segments_or <> i.occupied_mask) AS masks_out_of_step
FROM (SELECT trip_id, seat_id, SUM(segment_mask) AS segments_sum, BIT_OR(segment_mask) AS segments_or
        FROM ticket WHERE status = 'PAID' GROUP BY trip_id, seat_id) x
JOIN seat_inventory i ON i.trip_id = x.trip_id AND i.seat_id = x.seat_id;
SELECT (SELECT COUNT(*) FROM station) AS stations, (SELECT COUNT(*) FROM train) AS trains,
       (SELECT COUNT(*) FROM trip) AS trips, (SELECT COUNT(*) FROM seat) AS seats,
       (SELECT COUNT(*) FROM passenger) AS passengers,
       (SELECT COUNT(*) FROM seat_inventory) AS inventory_rows,
       (SELECT COUNT(*) FROM ticket) AS tickets, (SELECT COUNT(*) FROM refund) AS refunds;
