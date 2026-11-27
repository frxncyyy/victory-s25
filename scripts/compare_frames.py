# Compare VIctory frame captures (VICTORY_CAPTURE folders, frame-<n>.png) of two runs, e.g. the phone stack on the PC
# (scripts/pc_phonestack.ps1) against a native-D3D12 run: per frame mean luma, black fraction, mean abs difference,
# and a side-by-side PNG (A left, B right) written next to run A's captures (stays in work\).
# Usage: python -I scripts/compare_frames.py <capdir_A> [<capdir_B>]
import os, re, sys
from PIL import Image, ImageChops, ImageStat

def frames(d):
    out = {}
    for f in os.listdir(d):
        m = re.fullmatch(r'frame-(\d+)\.png', f)
        if m:
            out[int(m.group(1))] = os.path.join(d, f)
    return out

def stats(img):
    g = img.convert('L')
    h = g.histogram()
    n = sum(h)
    return ImageStat.Stat(g).mean[0], sum(h[:8]) / n

a = frames(sys.argv[1]); b = frames(sys.argv[2]) if len(sys.argv) > 2 else {}
for n in sorted(set(a) | set(b)):
    line = f'frame {n:6d}'
    ia = Image.open(a[n]).convert('RGB') if n in a else None
    ib = Image.open(b[n]).convert('RGB') if n in b else None
    for tag, im in (('A', ia), ('B', ib)):
        if im is not None:
            m, blk = stats(im)
            line += f'  {tag}: luma {m:6.1f} black {blk*100:5.1f}%'
    if ia is not None and ib is not None:
        if ib.size != ia.size:
            ib = ib.resize(ia.size)
        d = ImageStat.Stat(ImageChops.difference(ia, ib).convert('L')).mean[0]
        line += f'  |A-B| {d:5.1f}'
        sbs = Image.new('RGB', (ia.width * 2, ia.height))
        sbs.paste(ia, (0, 0)); sbs.paste(ib, (ia.width, 0))
        sbs.save(os.path.join(sys.argv[1], f'sbs-{n}.png'))
    print(line)
