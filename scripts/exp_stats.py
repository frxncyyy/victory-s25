"""Summarise one experiment.sh run into one CSV row (printed).
Args: outdir gameplay_epoch pull_epoch measure_s label md5 driver temp0 temp1 batt0 batt1 notes"""
import datetime as dt
import re
import sys

out, gp, pull, ms, label, md5, drv, t0, t1, b0, b1, notes = sys.argv[1:13]
gp, pull, ms = int(gp), int(pull), int(ms)
frames = []
if gp and pull:
    rows = []
    for line in open(f"{out}/frametimes.csv", encoding="utf-8", errors="replace"):
        parts = line.strip().split(",")
        try:
            rows.append((float(parts[0]), float(parts[1])))
        except (ValueError, IndexError):
            pass
    if rows:
        end = rows[-1][0] - (pull - (gp + ms))  # the last row was written about at the pull
        start = end - ms
        frames = [d for (e, d) in rows if start <= e <= end]
gpu = rss = 0
avail = 10**9
if gp:
    day = dt.datetime.fromtimestamp(gp).date()
    for line in open(f"{out}/run.txt", encoding="utf-8", errors="replace"):
        m = re.match(r"(\d\d:\d\d:\d\d) pid=\d+ rss=(\d+)MB swap=\d+MB avail=(\d+)MB gpu=(\d+)MB", line)
        if not m:
            continue
        t = dt.datetime.combine(day, dt.time.fromisoformat(m.group(1))).timestamp()
        if gp <= t <= gp + ms:
            rss, avail, gpu = max(rss, int(m.group(2))), min(avail, int(m.group(3))), max(gpu, int(m.group(4)))
s = sorted(frames)
n = len(s)
mean = sum(s) / n if n else 0
med = s[n // 2] if n else 0
p95 = s[min(n - 1, int(n * 0.95))] if n else 0
when = dt.datetime.now().strftime("%Y-%m-%d %H:%M")
gpt = dt.datetime.fromtimestamp(gp).strftime("%H:%M:%S") if gp else "none"
print(f"{when},{label},{md5},{drv},{n},{mean:.0f},{med:.0f},{p95:.0f},{gpu},{rss},{avail if avail < 10**9 else 0},"
      f"{int(t0 or 0)/10:.1f},{int(t1 or 0)/10:.1f},{b0},{b1},{gpt},\"{notes}\"")
