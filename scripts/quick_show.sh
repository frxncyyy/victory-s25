#!/bin/bash
# Quick check that the title's loading image reaches the screen: run_prologue for N s, then mean brightness of
# the game area of each screenshot (bright ~148 = loading image), then stop. Usage: quick_show.sh [seconds=110]
cd "$(dirname "$0")/.."
bash scripts/run_prologue.sh "${1:-110}" > logs/quick_show.txt 2>&1
D=$(grep -o "logs/watch_[0-9_]*" logs/quick_show.txt | tail -1)
bash scripts/stop.sh >/dev/null 2>&1
/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe -I -W ignore -c "
from PIL import Image; import glob
r=[]
for f in sorted(glob.glob('$D/*.png')):
    im=Image.open(f).convert('L').crop((450,150,1900,900)).resize((50,30)); px=list(im.getdata()); r.append(f'{sum(px)/len(px):.0f}')
print('$D', ' '.join(r))"
