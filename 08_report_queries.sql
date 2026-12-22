-- Read-only queries behind the screenshots in the report. Nothing is changed.
USE railway_ticket_db;

-- Figure 5: triggers
SELECT trigger_name, action_timing, event_manipulation, event_object_table
FROM information_schema.triggers
WHERE trigger_schema = 'railway_ticket_db'
ORDER BY event_object_table, event_manipulation, action_timing DESC;

-- Figure 7: tables and views
SELECT t.table_name, t.table_type, COUNT(*) AS column_count
FROM information_schema.tables t
JOIN information_schema.columns c
  ON c.table_schema = t.table_schema AND c.table_name = t.table_name
WHERE t.table_schema = 'railway_ticket_db'
GROUP BY t.table_name, t.table_type
ORDER BY t.table_type, t.table_name;

-- Figure 10: columns of the two central tables
SELECT table_name AS table_of_db, column_name, column_type AS data_type_and_values_allowed,
       is_nullable AS nulls, column_key AS key_type,
       IF(extra LIKE '%GENERATED%', 'generated', IFNULL(column_default, '')) AS default_value
FROM information_schema.columns
WHERE table_schema = 'railway_ticket_db' AND table_name IN ('seat_inventory', 'ticket')
ORDER BY table_name, ordinal_position;

-- Figure 11: every foreign key of the database
SELECT table_name AS child_table, GROUP_CONCAT(column_name ORDER BY ordinal_position) AS fk_columns,
       referenced_table_name AS parent_table,
       GROUP_CONCAT(referenced_column_name ORDER BY ordinal_position) AS parent_columns
FROM information_schema.key_column_usage
WHERE table_schema = 'railway_ticket_db' AND referenced_table_name IS NOT NULL
GROUP BY table_name, constraint_name, referenced_table_name
ORDER BY table_name, fk_columns;

-- Figure 16: join over seven tables, tickets of the demonstration trip
SELECT k.ticket_id, p.full_name, tr.train_code, tp.service_date, c.carriage_no, s.seat_label,
       k.from_seq, k.to_seq, k.price, k.channel, k.status, r.amount_returned
FROM ticket k
JOIN passenger p ON p.passenger_id = k.passenger_id
JOIN trip tp ON tp.trip_id = k.trip_id
JOIN train tr ON tr.train_id = tp.train_id
JOIN seat s ON s.seat_id = k.seat_id
JOIN carriage c ON c.carriage_id = s.carriage_id
LEFT JOIN refund r ON r.ticket_id = k.ticket_id
WHERE tp.service_date = '2027-01-10'
ORDER BY k.ticket_id;

-- Figure 17: paid tickets and revenue by seat class
SELECT sc.class_name, COUNT(*) AS paid_tickets, SUM(k.price) AS revenue, ROUND(AVG(k.price), 2) AS avg_price
FROM ticket k
JOIN seat_inventory i ON i.trip_id = k.trip_id AND i.seat_id = k.seat_id
JOIN seat_class sc ON sc.class_code = i.class_code
WHERE k.status = 'PAID'
GROUP BY sc.class_name
ORDER BY revenue DESC;

-- Figure 18: free seats per class on trip 1 from stop 1 to stop 6
SELECT sc.class_name, COUNT(*) AS seats,
       SUM(i.occupied_mask & fn_mask(1, 6) = 0) AS free_for_stops_1_to_6
FROM seat_inventory i
JOIN seat_class sc ON sc.class_code = i.class_code
WHERE i.trip_id = 1
GROUP BY sc.class_name
ORDER BY sc.class_name;
