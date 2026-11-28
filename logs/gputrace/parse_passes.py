"""Turnip u_trace "print" output, by render pass signature.

Usage: python parse_passes.py <trace.txt> [frames]
A pass is start_render_pass .. end_render_pass; its signature is the start's
size, attachment count, depth, load/store/clear bytes per pixel and bins, and
the end's tiled/sysmem mode and reason. Per signature: passes, GPU ms, draws,
LRZ state and reasons, and the bytes the pass loads and stores per bin pass
(GMEM: (load+store) CPP x pixels; sysmem: what the attachments are worth).
`frames` (optional) gives per-frame numbers.
"""
import collections
import re
import sys

PAT = re.compile(r'^(\d+)\s+([+-]\d+): (\w+)\s*(.*)$')


def fields(args):
    out = {}
    for part in args.split(', '):
        if '=' in part:
            k, v = part.split('=', 1)
            out[k.strip()] = v.strip()
    return out


def main(path, frames):
    sig_time = collections.Counter()
    sig_n = collections.Counter()
    sig_draws = collections.Counter()
    sig_bytes = collections.Counter()
    sig_lrz = collections.defaultdict(collections.Counter)
    warn_by_sig = collections.defaultdict(collections.Counter)
    start = None
    draws = 0
    warns = collections.Counter()
    with open(path, errors='replace') as f:
        for line in f:
            m = PAT.match(line)
            if not m:
                continue
            ts, ev, args = int(m.group(1)), m.group(3), m.group(4)
            if ev == 'start_render_pass':
                start = (ts, fields(args))
                draws = 0
                warns = collections.Counter()
            elif start and ev.startswith('start_draw'):
                draws += 1
            elif start and ev.startswith('warning_lrz'):
                r = re.search(r'reason=(.*)$', args)
                warns[(ev, r.group(1).strip() if r else '?')] += 1
            elif ev == 'end_render_pass' and start:
                t0, s = start
                e = fields(args)
                start = None
                dur = ts - t0
                if not 0 <= dur < 10_000_000_000:
                    continue
                w, h = int(s.get('width', 0)), int(s.get('height', 0))
                sig = (f"{w}x{h} rt={s.get('attachment_count')} depth={s.get('hasDepth')} "
                       f"clr/ld/st CPP={s.get('clearCPP')}/{s.get('loadCPP')}/{s.get('storeCPP')} "
                       f"bins={s.get('numberOfBins')} ({s.get('binWidth')}x{s.get('binHeight')}) "
                       f"tiled={e.get('tiledRender')} why={e.get('forceRenderModeReason')}")
                sig_time[sig] += dur
                sig_n[sig] += 1
                sig_draws[sig] += int(e.get('drawCount', draws) or draws)
                cpp = int(s.get('loadCPP', 0) or 0) + int(s.get('storeCPP', 0) or 0)
                sig_bytes[sig] += cpp * w * h
                sig_lrz[sig][(e.get('lrzStatus'), e.get('lrzDisableReason'))] += 1
                for k, v in warns.items():
                    warn_by_sig[sig][k] += v
    per = 1.0 / frames if frames else 1.0
    unit = 'per frame' if frames else 'in all'
    total = sum(sig_time.values())
    print(f"render passes {sum(sig_n.values())}, {total / 1e6 * per:.1f} ms {unit}")
    for sig, t in sig_time.most_common(15):
        print(f"\n{t / 1e6 * per:8.2f} ms {unit}  n={sig_n[sig] * per:.1f}  draws={sig_draws[sig] * per:.0f}  "
              f"ld+st {sig_bytes[sig] * per / 2**20:.1f} MB  {sig}")
        print("    lrz:", dict(sig_lrz[sig].most_common(3)))
        if warn_by_sig[sig]:
            print("    warnings:", {f"{k[0]}: {k[1]}": round(v * per, 1) for k, v in warn_by_sig[sig].most_common(4)})


if __name__ == '__main__':
    main(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 0.0)
