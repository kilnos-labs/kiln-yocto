#!/usr/bin/env python3
# File-by-file diff of two squashfs listings (unsquashfs -lls): Buildroot vs Yocto, normalised
# (/bin,/sbin,/lib merged into /usr, .so and dist-info versions, __pycache__ .pyc in place).
# Usage: sqdiff.py buildroot.lst yocto.lst out.tsv  (out: BR/YO-only entries and size deltas)
import sys,re,collections
def load(f):
    d={}
    for l in open(f):
        m=re.match(r'(\S)\S+ \S+\s+(\d+|\d+,\s*\d+) \S+ \S+ squashfs-root(.*)$',l.rstrip('\n'))
        if not m: continue
        t,sz,name=m.groups()
        if ' -> ' in name: name=name.split(' -> ',1)[0]
        d[name or '/']=(t,int(sz) if sz.isdigit() else 0)
    return d
def norm(p):
    p=re.sub(r'^/(usr/)?(s?bin)/','/usr/bin/',p); p=re.sub(r'^/lib/','/usr/lib/',p)
    m=re.match(r'(.*)/__pycache__/([^/]+)\.cpython-314(\.opt-\d)?\.pyc$',p)
    if m: return None if m.group(3) else m.group(1)+'/'+m.group(2)+'.pyc'
    p=re.sub(r'\.so(\.\d+)+$','.so.N',p)
    p=re.sub(r'-\d[\w.+]*\.(dist|egg)-info',r'-V.\1-info',p)
    p=re.sub(r'(lib\w+?)-\d+(\.\d+)*\.so',r'\1-V.so',p)
    return p
br=load(sys.argv[1]); yo=load(sys.argv[2])
nb=collections.defaultdict(list); ny=collections.defaultdict(list)
for p in br:
    n=norm(p); n and nb[n].append(p)
for p in yo:
    n=norm(p); n and ny[n].append(p)
sz=lambda d,ps: sum(d[p][1] for p in ps if d[p][0]=='-')
both=set(nb)&set(ny)
print('both',len(both),'onlyBR',len(set(nb)-set(ny)),'onlyYO',len(set(ny)-set(nb)))
# size deltas of common files
dl=sorted(((sz(yo,ny[n])-sz(br,nb[n]),n) for n in both),reverse=True)
print('common files: BR bytes',sum(sz(br,nb[n]) for n in both),'YO bytes',sum(sz(yo,ny[n]) for n in both))
with open(sys.argv[3],'w') as f:
    for n in sorted(set(nb)-set(ny)): f.write('BR\t%d\t%s\n'%(sz(br,nb[n]),n))
    for n in sorted(set(ny)-set(nb)): f.write('YO\t%d\t%s\n'%(sz(yo,ny[n]),n))
    for dd,n in dl: f.write('DELTA\t%d\t%s\n'%(dd,n))
