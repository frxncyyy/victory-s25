"""Symbolize driver crash addresses from Wine's handle_syscall_fault trace.
Usage: py -I symbolize_crash.py <run_dir> <unstripped.so>   (run_dir has logcat_full.txt and maps.txt)
Address -> module via maps; for libvulkan_freedreno the vaddr = addr - base of its offset-0 mapping."""
import re, sys, subprocess, os
d, so = sys.argv[1], sys.argv[2]
log = open(os.path.join(d, 'logcat_full.txt'), encoding='utf-8', errors='replace').read()
addrs = []
for m in re.finditer(r'handle_syscall_fault code=\S+ flags=\S+ addr=\S+ pc=0x([0-9a-f]+)', log): addrs.append(int(m.group(1), 16))
for m in re.finditer(r'handle_syscall_fault .*lr=([0-9a-f]+)', log): addrs.append(int(m.group(1), 16))
maps = [l.split() for l in open(os.path.join(d, 'maps.txt')) if l.strip()]
base = {}
for f in maps:
    if len(f) >= 6 and int(f[2], 16) == 0: base.setdefault(f[5], int(f[0].split('-')[0], 16))
out = []
for a in dict.fromkeys(addrs):
    mod = '?'
    for f in maps:
        lo, hi = (int(x, 16) for x in f[0].split('-'))
        if lo <= a < hi: mod = f[5] if len(f) >= 6 else '[anon]'; break
    rel = a - base.get(mod, 0)
    print(f'{a:#x} -> {mod} +{rel:#x}')
    if 'libvulkan_freedreno' in mod: out.append(f'{rel:#x}')
if out:
    sym = '/root/banners-a8xx/turnip_workdir/android-ndk-r29/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-symbolizer'
    wso = '/mnt/' + so[0].lower() + so[2:].replace('\', '/')
    r = subprocess.run(['wsl', '-d', 'Ubuntu-24.04', '--', sym, '--obj=' + wso, '--inlining', '--functions'] + out, capture_output=True, text=True)
    print(r.stdout, r.stderr)
