#!/bin/bash
# One prologue attempt: launch, press A past the account picker (no luma guessing), then watch with screenshots.
# Usage: run_prologue.sh [watch_seconds=600]
cd "$(dirname "$0")/.."
bash scripts/launch.sh | tail -1
for t in 30 12 12; do sleep $t; bash scripts/key.sh Enter:600; done
bash scripts/watch_run.sh "${1:-600}" 10
