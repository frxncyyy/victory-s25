#!/system/bin/sh
# Kill every process of uid $1 (default 10412 = app.gamenative), including leftovers reparented to init.
U=${1:-10412}
for p in $(ps -A -o PID=,UID= | awk -v u="$U" '$2==u {print $1}'); do kill -9 "$p" 2>/dev/null; done
