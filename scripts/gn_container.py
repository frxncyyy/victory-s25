"""Edit a GameNative container (.container JSON) on the phone, as root, over adb.

Usage: py -I gn_container.py <CONTAINER_ID> key=value ... [env+=VAR=VAL] [env-=VAR] [dx.key=val] [gfx.key=val]
  key=value      top-level JSON field (string; use json: prefix for raw JSON, e.g. wow64Mode=json:true)
  env+=VAR=VAL   set/replace VAR in envVars;  env-=VAR  remove VAR
  dx.key=val     set key in dxwrapperConfig;  gfx.key=val  set key in graphicsDriverConfig
Prints the resulting envVars/dxwrapper/graphics fields. Keeps owner/SELinux context of the file.
"""
import json, subprocess, sys, os, tempfile

SERIAL = os.environ.get("ADB_SERIAL", "192.168.178.132:5555")
BASE = "/data/data/app.gamenative/files/imagefs_shared/home"


def adb(*args, inp=None):
    r = subprocess.run(["adb", "-s", SERIAL, *args], input=inp, capture_output=True)
    if r.returncode != 0:
        sys.exit(f"adb {' '.join(args)} failed: {r.stderr.decode(errors='replace')}")
    return r.stdout


def kv_edit(s, key, val, sep=","):
    parts = [p for p in s.split(sep) if p and not p.startswith(key + "=")]
    if val is not None:
        parts.append(f"{key}={val}")
    return sep.join(parts)


def env_edit(s, var, val):
    parts = [p for p in s.split(" ") if p and not p.startswith(var + "=")]
    if val is not None:
        parts.append(f"{var}={val}")
    return " ".join(parts)


def main():
    cid, edits = sys.argv[1], sys.argv[2:]
    path = f"{BASE}/xuser-{cid}/.container"
    data = json.loads(adb("shell", f"su -c 'cat {path}'"))
    for e in edits:
        if e.startswith("env+="):
            var, val = e[5:].split("=", 1)
            data["envVars"] = env_edit(data.get("envVars", ""), var, val)
        elif e.startswith("env-prefix="):
            pre = e[len("env-prefix="):]
            data["envVars"] = " ".join(p for p in data.get("envVars", "").split(" ") if p and not p.startswith(pre))
        elif e.startswith("env-="):
            data["envVars"] = env_edit(data.get("envVars", ""), e[5:], None)
        elif e.startswith("dx."):
            k, v = e[3:].split("=", 1)
            data["dxwrapperConfig"] = kv_edit(data.get("dxwrapperConfig", ""), k, v)
        elif e.startswith("gfx."):
            k, v = e[4:].split("=", 1)
            data["graphicsDriverConfig"] = kv_edit(data.get("graphicsDriverConfig", ""), k, v)
        else:
            k, v = e.split("=", 1)
            data[k] = json.loads(v[5:]) if v.startswith("json:") else v
    blob = json.dumps(data, separators=(",", ":")).encode()
    tmp = "/data/local/tmp/vs25_container.json"
    adb("shell", f"cat > {tmp}", inp=blob)
    adb("shell", f"su -c 'cat {tmp} > {path} && rm {tmp}'")
    for k in ("envVars", "dxwrapper", "dxwrapperConfig", "graphicsDriver", "graphicsDriverConfig", "screenSize"):
        print(f"{k}: {data.get(k)}")


if __name__ == "__main__":
    main()
