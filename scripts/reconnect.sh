#!/bin/bash
# After a phone reboot: wait for the phone on USB, re-enable TCP adb permanently, re-apply non-persistent
# tweaks and collect the reboot reason into logs/reboot_<ts>/. Revert TCP persistence: setprop persist.adb.tcp.port ""
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
WIFI=192.168.178.132:5555
for i in $(seq 1 720); do
  S=$(adb devices | awk 'NR>1 && $2=="device" && $1 !~ /:/ {print $1; exit}')
  [ -n "$S" ] && break
  adb connect $WIFI >/dev/null 2>&1; adb devices | grep -q "^$WIFI\s*device" && { S=$WIFI; break; }
  sleep 5
done
[ -z "$S" ] && { echo "no phone after 1 h"; exit 1; }
echo "phone: $S at $(date +%T)"
A="adb -s $S"
O=logs/reboot_$(date +%Y%m%d_%H%M%S); mkdir -p $O
$A shell "su -c id" > $O/su.txt 2>&1; cat $O/su.txt
$A shell "getprop sys.boot.reason; getprop ro.boot.bootreason; getprop persist.sys.boot.reason.history; uptime" > $O/bootreason.txt 2>&1
$A shell "su -c 'ls -la /sys/fs/pstore; cat /sys/fs/pstore/console-ramoops* 2>/dev/null | tail -300'" > $O/pstore.txt 2>&1
$A shell "su -c 'dumpsys dropbox --print SYSTEM_LAST_KMSG 2>/dev/null | tail -300'" > $O/last_kmsg.txt 2>&1
$A shell "su -c 'dumpsys dropbox --print SYSTEM_RESTART 2>/dev/null | tail -100; dumpsys dropbox --print system_server_watchdog 2>/dev/null | head -80'" > $O/sysrestart.txt 2>&1
$A shell "su -c 'setprop persist.adb.tcp.port 5555'" ; [ "$S" != "$WIFI" ] && $A tcpip 5555
$A shell "su -c 'echo 1048576 > /proc/sys/vm/max_map_count; cat /proc/sys/vm/max_map_count'"
sleep 4; adb connect $WIFI; adb devices
echo "out: $O"; cat $O/bootreason.txt
