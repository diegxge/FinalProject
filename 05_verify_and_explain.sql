-- Run after 04_performance.sql
USE railway_ticket_db;
-- do the bit mask and the ticket search always agree? (every seat, every journey, 10 trips)
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 12),
checks AS (
  SELECT s.occupied_mask & fn_mask(a.i, b.i) = 0 AS free_by_mask,
         NOT EXISTS (SELECT 1 FROM ticket t
                      WHERE t.trip_id = s.trip_id AND t.seat_id = s.seat_id AND t.status = 'PAID'
                        AND t.from_seq < b.i AND t.to_seq > a.i) AS free_by_search
  FROM seat_inventory s
  JOIN n a ON TRUE
  JOIN n b ON b.i > a.i
  WHERE s.trip_id % 60 = 1)
SELECT COUNT(*) AS comparisons, SUM(free_by_mask <> free_by_search) AS disagreements FROM checks;

EXPLAIN SELECT COUNT(*) FROM seat_inventory WHERE trip_id = 300 AND class_code = 'S' AND occupied_mask & fn_mask(3, 7) = 0;
EXPLAIN SELECT SUM(price) FROM ticket WHERE sold_at >= '2026-11-15' AND sold_at < '2026-11-16' AND status = 'PAID';
SHOW TABLES;
SHOW CREATE TABLE seat_inventory;
