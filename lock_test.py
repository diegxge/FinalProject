"""Which seat rows stay locked after the seat-search statement?  (READ COMMITTED vs REPEATABLE READ)"""
import subprocess, time
DB = ["mysql", "-N", "-B", "railway_ticket_db"]
def sql(t): return subprocess.run(DB + ["-e", t], capture_output=True, text=True)
trip = sql("CALL sp_open_trip('M105', CURDATE() + INTERVAL 140 DAY, @t); SELECT @t").stdout.strip()
# the first five second-class seats are already sold on segment 1
sql(f"UPDATE seat_inventory SET occupied_mask = 1 WHERE trip_id={trip} AND class_code='S' ORDER BY seat_id LIMIT 5")
first = int(sql(f"SELECT MIN(seat_id) FROM seat_inventory WHERE trip_id={trip} AND class_code='S'").stdout)
for level in ("READ COMMITTED", "REPEATABLE READ"):
    a = subprocess.Popen(DB + ["-e", f"SET SESSION TRANSACTION ISOLATION LEVEL {level}; START TRANSACTION; "
        f"SELECT seat_id FROM seat_inventory FORCE INDEX (PRIMARY) WHERE trip_id={trip} AND class_code='S' "
        f"AND occupied_mask & 1 = 0 ORDER BY seat_id LIMIT 1 FOR UPDATE SKIP LOCKED; DO SLEEP(4); ROLLBACK;"],
        stdout=subprocess.PIPE, text=True)
    time.sleep(1.5)
    # a second buyer wants segment 2, for which the first five seats are free
    b = sql(f"SELECT seat_id - {first} + 1 FROM seat_inventory FORCE INDEX (PRIMARY) WHERE trip_id={trip} "
            f"AND class_code='S' AND occupied_mask & 2 = 0 ORDER BY seat_id LIMIT 1 FOR UPDATE SKIP LOCKED")
    first_got = int(a.communicate()[0]) - first + 1
    print(f"{level:16s} buyer A locks seat no. {first_got}; buyer B (other segment) is given seat no. {b.stdout.strip()}")
