-- Performance experiments. Run once, after 01 and 02.
USE railway_ticket_db;
DROP TABLE IF EXISTS perf_result;
CREATE TABLE perf_result (
  test_id CHAR(2) NOT NULL, variant VARCHAR(40) NOT NULL,
  runs INT NOT NULL, avg_ms DECIMAL(12,3) NOT NULL,
  PRIMARY KEY (test_id, variant)
);
DROP PROCEDURE IF EXISTS sp_bench;
DELIMITER $$
CREATE PROCEDURE sp_bench(IN p_case VARCHAR(8), IN p_test CHAR(2), IN p_variant VARCHAR(40), IN p_runs INT)
BEGIN
  DECLARE i INT DEFAULT 0;
  DECLARE t0 DATETIME(6);
  DECLARE v DECIMAL(20,2);
  DECLARE v_trip INT;
  WHILE i <= p_runs DO          -- run 0 warms the cache and is not timed
    IF i = 1 THEN SET t0 = SYSDATE(6); END IF;
    SET v_trip = 1 + (i * 37) % 600;     -- a different trip on every run
    CASE p_case
      WHEN 'OVERLAP' THEN        -- free seats from stop 3 to stop 7: search the tickets
        SELECT COUNT(*) INTO v FROM seat_inventory s
         WHERE s.trip_id = v_trip AND s.class_code = 'S'
           AND NOT EXISTS (SELECT 1 FROM ticket t
                            WHERE t.trip_id = s.trip_id AND t.seat_id = s.seat_id
                              AND t.status = 'PAID' AND t.from_seq < 7 AND t.to_seq > 3);
      WHEN 'BITMASK' THEN        -- the same question answered by the mask
        SELECT COUNT(*) INTO v FROM seat_inventory
         WHERE trip_id = v_trip AND class_code = 'S' AND occupied_mask & fn_mask(3, 7) = 0;
      WHEN 'OFFSET' THEN SELECT SUM(price) INTO v FROM
           (SELECT price FROM ticket ORDER BY ticket_id LIMIT 20 OFFSET 250000) x;
      WHEN 'KEYSET' THEN SELECT SUM(price) INTO v FROM
           (SELECT price FROM ticket WHERE ticket_id > 250000 ORDER BY ticket_id LIMIT 20) x;
      WHEN 'TAKINGS' THEN SELECT SUM(price) INTO v FROM ticket
         WHERE sold_at >= '2026-11-15' AND sold_at < '2026-11-16' AND status = 'PAID';
    END CASE;
    SET i = i + 1;
  END WHILE;
  REPLACE INTO perf_result
  VALUES (p_test, p_variant, p_runs, ROUND(TIMESTAMPDIFF(MICROSECOND, t0, SYSDATE(6)) / p_runs / 1000, 3));
END$$

-- insert p_rows single rows, committing every row or only once
DROP PROCEDURE IF EXISTS sp_insert_test$$
CREATE PROCEDURE sp_insert_test(IN p_rows INT, IN p_one_tx BOOLEAN, IN p_variant VARCHAR(40))
BEGIN
  DECLARE i INT DEFAULT 0;
  DECLARE t0 DATETIME(6) DEFAULT SYSDATE(6);
  IF p_one_tx THEN START TRANSACTION; END IF;
  WHILE i < p_rows DO
    INSERT INTO w_test (note) VALUES ('sale record');
    SET i = i + 1;
  END WHILE;
  IF p_one_tx THEN COMMIT; END IF;
  REPLACE INTO perf_result
  VALUES ('T4', p_variant, 1, TIMESTAMPDIFF(MICROSECOND, t0, SYSDATE(6)) / 1000);
END$$
DELIMITER ;
ANALYZE TABLE seat_inventory, ticket;

-- Test 1: which seats are free for part of the route?
CALL sp_bench('OVERLAP','T1','1 ticket search, default FK index',100);
CREATE INDEX idx_overlap ON ticket(trip_id, seat_id, status, from_seq, to_seq);
CALL sp_bench('OVERLAP','T1','2 ticket search, covering index',100);
CALL sp_bench('BITMASK','T1','3 bit mask on seat_inventory',100);

-- Test 2: a deep page of the sales list
CALL sp_bench('OFFSET','T2','1 LIMIT with OFFSET 250000',20);
CALL sp_bench('KEYSET','T2','2 keyset: ticket_id > 250000',20);

-- Test 3: one day of takings
CALL sp_bench('TAKINGS','T3','1 no index on sold_at',20);
CREATE INDEX idx_sold ON ticket(sold_at);
CALL sp_bench('TAKINGS','T3','2 index (sold_at)',20);
CREATE INDEX idx_sold_cover ON ticket(sold_at, status, price);
DROP INDEX idx_sold ON ticket;
CALL sp_bench('TAKINGS','T3','3 covering (sold_at,status,price)',20);

-- Test 4: cost of committing
DROP TABLE IF EXISTS w_test;
CREATE TABLE w_test (id INT AUTO_INCREMENT PRIMARY KEY, note VARCHAR(30));
CALL sp_insert_test(2000, FALSE, '1 autocommit, 2000 commits');
CALL sp_insert_test(2000, TRUE,  '2 one transaction, 1 commit');
DROP TABLE w_test;

SELECT test_id, variant, runs, avg_ms FROM perf_result ORDER BY test_id, variant;
