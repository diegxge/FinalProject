"""One passenger sends 20 purchases for the same journey at the same moment: only one may succeed."""
import subprocess, collections
DB = ["mysql", "-N", "-B", "railway_ticket_db"]
def sql(t): return subprocess.run(DB + ["-e", t], capture_output=True, text=True, check=True).stdout.strip()
trip = sql("CALL sp_open_trip('M103', CURDATE() + INTERVAL 120 DAY, @t); SELECT @t")
start = float(sql("SELECT UNIX_TIMESTAMP(NOW(6)) + 3"))
procs = [subprocess.Popen(DB + ["-e", f"DO SLEEP(GREATEST(0, {start} - UNIX_TIMESTAMP(NOW(6)))); "
         f"CALL sp_sell(777, {trip}, 'BJN', 'NJS', 'S', 'APP', @x);"],
         stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) for _ in range(20)]
result = collections.Counter()
for p in procs:
    _, err = p.communicate()
    result["accepted" if p.returncode == 0 else err.strip().split(": ", 1)[-1]] += 1
for k, v in sorted(result.items()): print(f"{v:3d}  {k}")
