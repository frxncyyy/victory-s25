import re,sys,collections
pat=re.compile(r'^(\d+)\s+([+-]\d+): (start|end)_(\w+)\s*(.*)$')
key=sys.argv[2]  # substring identifying the pass
gap=None; out=collections.Counter(); cb_change=0; n=0; last_cb=None
inside=False
for line in open(sys.argv[1],errors='replace'):
    m=pat.match(line)
    if not m: continue
    se,ev,args=m[3],m[4],m[5]
    if se=='start' and ev=='render_pass':
        cb=re.search(r'command_buffer_handle=(\d+)',args); cb=cb[1] if cb else None
        if key in args:
            if gap is not None:
                sig=tuple(sorted(gap.items()))
                same = (cb==last_cb)
                out[(same,sig)]+=1; n+=1
            gap=None; inside=True; last_cb=cb
            continue
        else:
            if gap is not None:
                w=re.search(r'width=(\d+), height=(\d+), attachment_count=(\d+)',args)
                gap['pass '+('%sx%s rt%s'%w.groups() if w else '?')]+=1
    if se=='end' and ev=='render_pass' and inside:
        inside=False; gap=collections.Counter(); continue
    if gap is not None and se=='start' and ev not in ('cmd_buffer',) and not ev.startswith('draw') and ev not in ('render_pass','gmem_load','gmem_store','binning_ib','sysmem_resolve','gmem_resolve','gmem_clear','sysmem_clear','sysmem_clear_all','gmem_clear_all'):
        gap[ev]+=1
    if gap is not None and se=='start' and ev=='cmd_buffer':
        gap['(new command buffer)']+=1
print('gaps',n)
for (same,sig),c in out.most_common(15):
    print(c, 'same cmdbuf' if same else 'other cmdbuf', dict(sig))
