-- Each statement after USE and SET is MEANT TO FAIL. Run them one at a time (Ctrl+Enter).
-- Run after 02_railway_demo.sql.
USE railway_ticket_db;
SET @trip := (SELECT trip_id FROM trip WHERE service_date = '2027-01-10');
-- 1. insert directly into a seat that is already sold for these segments
INSERT INTO ticket (trip_id, seat_id, passenger_id, from_seq, to_seq, price, channel, sold_at) SELECT trip_id, seat_id, 9, from_seq, to_seq, 100, 'WEB', NOW() FROM ticket WHERE trip_id = @trip AND status = 'PAID' LIMIT 1;
-- 2. the same passenger cannot be in two seats at once
CALL sp_sell(2, @trip, 'NJS', 'SHQ', 'F', 'APP', @x);
-- 3. wrong direction for this train
CALL sp_sell(5, @trip, 'SHQ', 'BJN', 'S', 'APP', @x);
-- 4. a ticket that is already refunded
CALL sp_refund((SELECT MIN(ticket_id) FROM ticket WHERE trip_id = @trip));
-- 5. editing the journey of a sold ticket
UPDATE ticket SET to_seq = 12 WHERE trip_id = @trip AND status = 'PAID' ORDER BY ticket_id DESC LIMIT 1;
-- 6. a seat that belongs to another train
INSERT INTO ticket (trip_id, seat_id, passenger_id, from_seq, to_seq, price, channel, sold_at) VALUES (@trip, 6000, 9, 1, 2, 100, 'WEB', NOW());
-- 7. deleting a sold ticket (it would leave its seat marked as sold)
DELETE FROM ticket WHERE ticket_id = 1;
