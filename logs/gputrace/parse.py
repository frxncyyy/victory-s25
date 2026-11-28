import re, sys, collections
# Turnip u_trace "print" output: lines "<ts> +<delta>: <event> args". start_X/end_X pairs; end's delta ~ duration since previous line.
tot = collections.Counter(); cnt = collections.Counter(); rp_reason = collections.Counter(); cs = collections.Counter()
stack = {}
elapsed = 0; nsub = 0
pat = re.compile(r'^(\d+)\s+([+-]\d+): (\w+)\s*(.*)$')
last_start = {}
with open(sys.argv[1], errors='replace') as f:
    for line in f:
        if line.startswith('ELAPSED:'):
            elapsed += int(line.split()[1]); nsub += 1; continue
        m = pat.match(line)
        if not m: continue
        ts, d, ev, args = int(m.group(1)), int(m.group(2)), m.group(3), m.group(4)
        if ev.startswith('start_'):
            k = ev[6:]; last_start[k] = (ts, args)
        elif ev.startswith('end_'):
            k = ev[4:]
            if k in last_start:
                t0, a = last_start.pop(k); dur = ts - t0
                if 0 <= dur < 10_000_000_000:
                    tot[k] += dur; cnt[k] += 1
                    if k == 'render_pass':
                        r = re.search(r'forceRenderModeReason=([^,]*)', args); rp_reason[r.group(1) if r else '?'] += dur
                    if k in ('compute', 'compute_indirect'):
                        s = re.search(r'cs_sha1=([0-9a-f]{12})', a); cs[s.group(1) if s else '?'] += dur
print(f"submissions {nsub}, ELAPSED sum {elapsed/1e6:.1f} ms")
for k, v in tot.most_common(25): print(f"{k:28s} {v/1e6:10.1f} ms  n={cnt[k]}")
print("render_pass by forceRenderModeReason (ms):", {k: round(v/1e6,1) for k, v in rp_reason.most_common(6)})
print("top compute shaders (ms):", [(k, round(v/1e6,1)) for k, v in cs.most_common(10)])
