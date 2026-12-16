#!/usr/bin/env python3
# release-diff.py DIR-A DIR-B: what differs between two release folders, entry by entry
# (zip entries: order, dates, attributes, extra fields, CRC; .swu cpio headers and data)
import sys, os, zipfile, hashlib, io
def cpio(b):
    out=[]; o=0
    while o < len(b):
        h=b[o:o+110]
        if h[:6] not in (b"070701", b"070702"): out.append(("?", o)); break
        f=[int(h[6+8*i:14+8*i],16) for i in range(13)]
        ns=f[11]; fs=f[6]
        name=b[o+110:o+110+ns-1].decode()
        o2=(o+110+ns+3)&~3; data=b[o2:o2+fs]; o=(o2+fs+3)&~3
        out.append((name, dict(ino=f[0],mode=f[1],uid=f[2],gid=f[3],nlink=f[4],mtime=f[5],size=fs,dev=(f[7],f[8]),rdev=(f[9],f[10]),chk=f[12]), hashlib.sha256(data).hexdigest()[:12]))
        if name=="TRAILER!!!": break
    return out
def zdesc(b):
    z=zipfile.ZipFile(io.BytesIO(b)); r=[]
    for i in z.infolist():
        r.append((i.filename, dict(date=i.date_time, attr=hex(i.external_attr), sys=i.create_system, ctype=i.compress_type, extra=i.extra.hex()[:40], crc=hex(i.CRC), size=i.file_size)))
    return r
a,b=sys.argv[1],sys.argv[2]
for f in sorted(os.listdir(a)):
    pa,pb=os.path.join(a,f),os.path.join(b,f)
    if not os.path.isfile(pb): print(f,"missing in",b); continue
    A,B=open(pa,"rb").read(),open(pb,"rb").read()
    print("==",f,"same" if A==B else "DIFFERENT", len(A), len(B))
    if A==B: continue
    if f.endswith(".zip"):
        da,db=zdesc(A),zdesc(B)
        print("  order same:", [x[0] for x in da]==[x[0] for x in db])
        mb=dict(db)
        for n,d in da:
            e=mb.get(n)
            if e!=d: print("  ",n, {k:(d[k],e[k] if e else None) for k in d if not e or d[k]!=e[k]})
        z1,z2=zipfile.ZipFile(io.BytesIO(A)),zipfile.ZipFile(io.BytesIO(B))
        print("  comment:",z1.comment[:40],z2.comment[:40])
    elif f.endswith(".swu"):
        ca,cb=cpio(A),cpio(B)
        for x,y in zip(ca,cb):
            if x!=y: print("  ",x[0], {k:(x[1][k],y[1][k]) for k in x[1] if x[1][k]!=y[1][k]}, "data" if x[2]!=y[2] else "")
    elif f.endswith(".log") or f=="SHA256SUMS":
        pass
