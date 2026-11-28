#!/system/bin/sh
# Lists files whose first 64 bytes are all zero (a crash/reboot leaves files zero-filled, D19/D20).
# Usage (root): sh phone_zero_scan.sh <dir> [<dir> ...]
for d in "$@"; do
  n=0; z=0
  find "$d" -type f -size +0 | while read -r f; do
    h=$(head -c 64 "$f" | od -An -tx1 | tr -d ' \n' | tr -d 0)
    if [ -z "$h" ]; then echo "ZERO $f"; fi
  done
  echo "scanned $d: $(find "$d" -type f | wc -l) files"
done
