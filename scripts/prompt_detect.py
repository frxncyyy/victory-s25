"""Exit 0 if a phone screenshot shows the prologue's first gameplay prompt ("L Move around / R Move the camera").
Calibrated on r23 (logs/watch_20261128_045740 066-074: mean ~55, ~1440 bright pixels in the box; other frames 0)."""
import sys
from PIL import Image

try:
    im = Image.open(sys.argv[1]).convert("L").crop((250, 295, 510, 365))
except Exception:  # screenshot still being written
    sys.exit(1)
px = list(im.getdata())
mean = sum(px) / len(px)
bright = sum(1 for v in px if v > 200)
sys.exit(0 if 40 <= mean <= 75 and 1000 <= bright <= 2500 else 1)
