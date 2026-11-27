#!/bin/bash
# Wait for the title's account picker (dark screen, mean luma < 45 in the centre) and press A until it is gone.
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"; PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
T="$(cygpath -w /tmp)\pp.png"
lum(){ $A exec-out screencap -p > /tmp/pp.png; $PY -I -c "from PIL import Image,ImageStat;im=Image.open(r'$T').convert('L').crop((600,200,1700,900));print(int(ImageStat.Stat(im).mean[0]))"; }
for i in $(seq 1 40); do
  l=$(lum); pid=$($A shell "su -c 'pgrep -f \"victory.exe run\" | head -1'" | tr -d '\r')
  [ -z "$pid" ] && { echo "no victory yet ($i)"; sleep 5; continue; }
  if [ "$l" -lt 45 ] && [ "$l" -gt 20 ]; then echo "picker? luma=$l -> A"; bash "$(dirname "$0")/key.sh" Enter:600; sleep 6; l2=$(lum); echo "after luma=$l2"; [ "$l2" -ge 45 ] && { echo passed; exit 0; }; else echo "luma=$l"; fi
  sleep 5
done; exit 1
