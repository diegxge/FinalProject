-- Four extra integrity guards. Run after 01_railway_build.sql (safe to run again).
-- They stop wrong rows typed directly into seat_inventory or refund.
-- Only triggers are added: no table or row is changed.
USE railway_ticket_db;
DROP TRIGGER IF EXISTS trg_inventory_bi;
DROP TRIGGER IF EXISTS trg_inventory_bu;
DROP TRIGGER IF EXISTS trg_refund_bi;
DROP TRIGGER IF EXISTS trg_refund_bu;
DELIMITER $$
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
