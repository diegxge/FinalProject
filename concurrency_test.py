"""50 buyers press 'pay' at the same moment for the 20 business seats of an empty train.
Wave 1: Beijing South -> Xuzhou East.  Wave 2: Xuzhou East -> Shanghai Hongqiao (same seats).
Run after 01_railway_build.sql.  Needs the mysql command-line client on PATH.
Store your login once (it will ask for the password):
    mysql_config_editor set --login-path=client --user=root --password"""
import subprocess, collections
DB = ["mysql", "-N", "-B", "railway_ticket_db"]

def sql(text):
    r = subprocess.run(DB + ["-e", text], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(r.stderr)
    return r.stdout.strip()

trip = sql("CALL sp_open_trip('M101', CURDATE() + INTERVAL 100 DAY, @t); SELECT @t")

def wave(first_passenger, frm, to):
    start = float(sql("SELECT UNIX_TIMESTAMP(NOW(6)) + 3"))
    procs = [subprocess.Popen(DB + ["-e",
             f"DO SLEEP(GREATEST(0, {start} - UNIX_TIMESTAMP(NOW(6)))); "
             f"CALL sp_sell({first_passenger+i}, {trip}, '{frm}', '{to}', 'B', 'APP', @x);"],
             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) for i in range(50)]
    result = collections.Counter()
    for p in procs:
        _, err = p.communicate()
        result["accepted" if p.returncode == 0 else err.strip().split(": ", 1)[-1]] += 1
    print(f"{frm} -> {to}")
    for k, v in sorted(result.items()):
        print(f"  {v:3d}  {k}")

wave(1000, "BJN", "XZE")
wave(2000, "XZE", "SHQ")
print("tickets, distinct seats, seats full for the whole route:")
print(sql(f"SELECT (SELECT COUNT(*) FROM ticket WHERE trip_id={trip}), "
          f"(SELECT COUNT(DISTINCT seat_id) FROM ticket WHERE trip_id={trip}), "
          f"(SELECT COUNT(*) FROM seat_inventory WHERE trip_id={trip} AND class_code='B' "
          f"AND occupied_mask=fn_mask(1,12))"))
