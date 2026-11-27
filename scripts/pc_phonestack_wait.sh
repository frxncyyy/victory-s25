#!/bin/bash
# Wait for the shared GPU lock (work/pc_gpu.lock) to be free, then run scripts/pc_phonestack.ps1 with the given
# arguments; retries when the other agent takes the lock first (launcher exit 2). Usage: pc_phonestack_wait.sh -Label x ...
cd "$(dirname "$0")"
while true; do
  while [ -d /c/Users/Pluto/Documents/work/pc_gpu.lock ]; do sleep 1; done
  powershell -NoProfile -ExecutionPolicy Bypass -File pc_phonestack.ps1 "$@"
  [ $? -ne 2 ] && break
  sleep 2
done
