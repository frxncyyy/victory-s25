#!/bin/bash
# Verify that every file named in the package layout XML exists (non-empty) in the dump dir ($1)
D="${1:-.}"
grep -o 'DestinationPath="[^"]*" Include="[^"]*"' "$D"/layout_*.xml \
  | awk -F'"' '{p=$2 $4; gsub(/\\/,"/",p); sub(/^\//,"",p); print p}' | sort -u > /tmp/lay.txt
echo "layout entries: $(wc -l < /tmp/lay.txt)"
m=0; while read -r p; do [ -s "$D/$p" ] || { echo "MISSING/EMPTY $p"; m=$((m+1)); }; done < /tmp/lay.txt
echo "missing=$m"
