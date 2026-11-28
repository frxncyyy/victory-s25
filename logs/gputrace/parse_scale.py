"""Split a Turnip u_trace "print" capture into GPU time that follows the render size and time that does not,
and predict the frame's GPU time at another VICTORY_RENDER_SCALE.

Usage: python parse_scale.py <trace.txt> <frames> [render WxH, default 640x360] [output WxH, default 1280x720]
                             [scales to predict, default 0.4,0.35]

Render passes: by their size. A pass the render size or a power-of-two fraction of it (to 1/16 a side; also the
size rounded up to 16 or 64, as targets are) follows the render scale; the output size (and fractions) follows
VICTORY_OUTPUT only; any other size (shadow maps, cubes, atlases, LUTs) is fixed.
Compute: by the threads a dispatch runs (local size x groups) against the render and output pixel counts
(within 20 %, also /4 and /16 for half and quarter size passes); indirect dispatches are counted apart (their
size is in GPU memory), and so are dispatches of fewer than 4096 threads (per-dispatch cost).
Our own fixed-size grids (the ambient stand-in's 160x90 points) look like render-size work: check the list.
Everything else (copies, blits, clears, fills, idle between) is fixed.
The prediction scales only the render-size share, by (scale / current scale)^2, the current scale being
render width / output width.
"""
import collections
import re
import sys

PAT = re.compile(r'^(\d+)\s+([+-]\d+): (start|end)_(\w+)\s*(.*)$')


def fields(args):
    out = {}
    for part in args.split(', '):
        if '=' in part:
            k, v = part.split('=', 1)
            out[k.strip()] = v.strip()
    return out


def near(n, target):
    return target > 0 and abs(n - target) <= 0.2 * target


def kind_of_size(w, h, rw, rh, ow, oh):
    for (bw, bh), name in (((rw, rh), 'render'), ((ow, oh), 'output')):
        for dx in (1, 2, 4, 8, 16):
            for dy in (1, 2, 4, 8, 16):
                if abs(w - bw // dx) <= 64 // dx + 1 and abs(h - bh // dy) <= 64 // dy + 1:
                    return name
    return 'fixed'


def kind_of_threads(n, rw, rh, ow, oh):
    if n < 4096:
        return 'small'
    for base, name in ((rw * rh, 'render'), (ow * oh, 'output')):
        for d in (1, 2, 4, 8, 16, 32, 64):
            if near(n, base / d):
                return name
    return 'fixed'


def main():
    path, frames = sys.argv[1], float(sys.argv[2])
    rw, rh = map(int, (sys.argv[3] if len(sys.argv) > 3 else '640x360').split('x'))
    ow, oh = map(int, (sys.argv[4] if len(sys.argv) > 4 else '1280x720').split('x'))
    scales = [float(s) for s in (sys.argv[5] if len(sys.argv) > 5 else '0.4,0.35').split(',')]
    open_at = {}
    by = collections.Counter()
    detail = collections.Counter()
    span = [None, None]
    with open(path, errors='replace') as f:
        for line in f:
            m = PAT.match(line)
            if not m:
                continue
            ts, se, ev, args = int(m.group(1)), m.group(3), m.group(4), m.group(5)
            span[0] = ts if span[0] is None else min(span[0], ts)
            span[1] = ts if span[1] is None else max(span[1], ts)
            if se == 'start':
                open_at[ev] = (ts, args)
                continue
            if ev not in open_at:
                continue
            t0, a = open_at.pop(ev)
            dur = ts - t0
            if not 0 <= dur < 10_000_000_000 or ev == 'cmd_buffer':
                continue
            s = fields(a)
            if ev == 'render_pass':
                w, h = int(s.get('width', 0)), int(s.get('height', 0))
                k = kind_of_size(w, h, rw, rh, ow, oh)
                by['pass ' + k] += dur
                detail[(f'pass {k}', f'{w}x{h} rt={s.get("attachment_count")}')] += dur
            elif ev in ('compute', 'compute_indirect'):
                if ev == 'compute_indirect' or s.get('indirect') == '1':
                    k = 'indirect'
                else:
                    try:
                        n = 1
                        for key in ('local_size_x', 'local_size_y', 'local_size_z', 'num_groups_x', 'num_groups_y', 'num_groups_z'):
                            n *= int(s.get(key, 1))
                    except ValueError:
                        n = 0
                    k = kind_of_threads(n, rw, rh, ow, oh)
                by['compute ' + k] += dur
                sha = re.search(r'cs_sha1=([0-9a-f]{8})', a)
                detail[(f'compute {k}', sha.group(1) if sha else '?')] += dur
            elif ev.startswith('draw') or ev in ('gmem_load', 'gmem_store', 'sysmem_resolve', 'gmem_resolve', 'binning_ib', 'draw_ib_gmem', 'draw_ib_sysmem'):
                continue  # inside render passes: counted with them
            else:
                by['other ' + ev] += dur
    ms = lambda t: t / 1e6 / frames
    total = sum(by.values())
    print(f"traced GPU work {ms(total):.1f} ms a frame (events summed; overlapping events counted twice)")
    for k, t in by.most_common():
        print(f"  {k:28s} {ms(t):8.1f} ms")
    render = by['pass render'] + by['compute render']
    cur = rw / ow
    print(f"follows the render size: {ms(render):.1f} ms; follows the output size: {ms(by['pass output'] + by['compute output']):.1f} ms; "
          f"indirect {ms(by['compute indirect']):.1f}; small dispatches {ms(by['compute small']):.1f}; the rest fixed")
    for s in scales:
        f = (s / cur) ** 2
        print(f"  at RENDER_SCALE {s}: the render-size share {ms(render):.1f} -> {ms(render) * f:.1f} ms, "
              f"the frame's traced work {ms(total):.1f} -> {ms(total - render + render * f):.1f} ms")
    print("heaviest of each kind:")
    for (k, what), t in sorted(detail.items(), key=lambda x: -x[1])[:25]:
        print(f"  {ms(t):7.2f} ms  {k:18s} {what}")


if __name__ == '__main__':
    main()
