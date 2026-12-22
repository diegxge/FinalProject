-- One seat, several passengers. Run once, after 01_railway_build.sql.
USE railway_ticket_db;
-- open a new, completely empty service of train M101
CALL sp_open_trip('M101', '2027-01-10', @trip);

-- passengers 1 and 2 travel on different parts of the line: SAME seat
CALL sp_sell(1, @trip, 'BJN', 'XZE', 'S', 'APP', @t1);
CALL sp_sell(2, @trip, 'XZE', 'SHQ', 'S', 'APP', @t2);
-- passenger 3 overlaps both, so the next seat is chosen
CALL sp_sell(3, @trip, 'JNW', 'NJS', 'S', 'WEB', @t3);
-- passenger 1 is refunded; the released segments are sold again
CALL sp_refund(@t1);
CALL sp_sell(4, @trip, 'BJN', 'JNW', 'S', 'COUNTER', @t4);

SELECT ticket_id, passenger, from_station, to_station, carriage_no, seat_label,
       price, status, segment_bits
FROM v_ticket_detail WHERE trip_id = @trip ORDER BY ticket_id;

SELECT l.log_id, l.ticket_id, l.action, LPAD(BIN(l.occupied_after), 11, '0') AS seat_mask_after
FROM ticket_log l JOIN ticket t ON t.ticket_id = l.ticket_id
WHERE t.trip_id = @trip ORDER BY l.log_id;

-- load factor of each segment on one of the busy sample trips
SELECT segment_no, from_station, to_station, seats, sold, load_percent
FROM v_segment_load WHERE trip_id = 1 ORDER BY segment_no;
