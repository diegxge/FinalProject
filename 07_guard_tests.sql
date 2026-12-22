-- Each statement after USE is MEANT TO FAIL. Run them one at a time (Ctrl+Enter).
-- Run after 06_integrity_guards.sql.
USE railway_ticket_db;
-- 8. add a seat of another train to the inventory of trip 1
INSERT INTO seat_inventory (trip_id, class_code, seat_id) VALUES (1, 'B', 6000);
-- 9. change the class of an existing inventory row
UPDATE seat_inventory SET class_code = 'F' WHERE trip_id = 1 AND seat_id = 1;
-- 10. record a refund for a ticket that is still paid
INSERT INTO refund VALUES ((SELECT MIN(ticket_id) FROM ticket WHERE status = 'PAID'), 0, 1, NOW());
-- 11. rewrite the amounts of an existing refund
UPDATE refund SET fee = 0 ORDER BY ticket_id DESC LIMIT 1;
