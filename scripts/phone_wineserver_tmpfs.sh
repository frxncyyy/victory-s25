#!/system/bin/sh
# Mount a tmpfs over the Wine prefix's .wineserver dir (where wineserver keeps section/mapping temp files),
# in the init mount namespace so app namespaces see it. Revert: umount that dir (with the app stopped).
D=/data/user/0/app.gamenative/files/imagefs_shared/home/xuser-CUSTOM_GAME_1002/.wine/.wineserver
CTX=u:object_r:app_data_file:s0:c156,c257,c512,c768
grep -q " $D " /proc/1/mountinfo && { echo "already mounted"; exit 0; }
rm -rf "$D"/server-* 2>/dev/null
nsenter -t 1 -m -- mount -t tmpfs -o size=14g,mode=0700,uid=10412,gid=10412 tmpfs "$D" && nsenter -t 1 -m -- chcon $CTX "$D" && echo mounted
grep " $D " /proc/1/mountinfo | cut -c1-200
ls -laZ "$D"
