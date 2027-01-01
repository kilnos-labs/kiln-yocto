#!/usr/bin/env python3
"""Make Kiln's release archives reproducible, in place, without changing
what they hold.

    release-normalize.py EPOCH FILE...

FILE.zip: the entries sorted by name, every date EPOCH (UTC), no extra
fields (Info-ZIP's mtime/uid/gid), the same names, bytes and Unix modes;
stored entries stay stored, deflated ones are deflated again at level 9
(zlib is deterministic for the same input and level).
FILE.swu (cpio newc): the entries keep their order (swupdate reads
sw-description first); every mtime EPOCH, inode numbers 1, 2, 3... (no
two entries share an inode); names, modes, owners, link counts and data
unchanged.

What differs between two runs of Kiln's tools is only that metadata (the
time of the run, the order a folder is read in); the squashfs images are
already bit-identical. EPOCH: the Kiln commit's time (the callers: scripts/ad5x-test.sh,
meta-ad5x's ad5x-release-files.sh, meta-neptune4max's n4m-release-files.sh).
"""
import os
import sys
import time
import zipfile


def norm_zip(path, epoch):
    dt = time.gmtime(max(epoch, 315532800))[:6]   # zip dates start in 1980
    tmp = path + ".norm"
    with zipfile.ZipFile(path) as src, zipfile.ZipFile(tmp, "w") as dst:
        for info in sorted(src.infolist(), key=lambda i: i.filename):
            data = src.read(info)
            out = zipfile.ZipInfo(info.filename, date_time=dt)
            out.create_system = 3
            out.external_attr = info.external_attr
            out.compress_type = info.compress_type
            if info.compress_type == zipfile.ZIP_DEFLATED:
                dst.writestr(out, data, compresslevel=9)
            else:
                dst.writestr(out, data)
    with zipfile.ZipFile(path) as a, zipfile.ZipFile(tmp) as b:
        old = {i.filename: (i.CRC, i.file_size, i.external_attr) for i in a.infolist()}
        new = {i.filename: (i.CRC, i.file_size, i.external_attr) for i in b.infolist()}
        if old != new:
            os.unlink(tmp)
            sys.exit("release-normalize: %s: contents changed while rewriting" % path)
    os.replace(tmp, path)


def norm_cpio(path, epoch):
    with open(path, "rb") as f:
        b = bytearray(f.read())
    o, n, seen = 0, 0, set()
    while True:
        magic = bytes(b[o:o + 6])
        if magic not in (b"070701", b"070702"):
            sys.exit("release-normalize: %s: not cpio newc at %d" % (path, o))
        field = lambda i: int(b[o + 6 + 8 * i:o + 14 + 8 * i], 16)
        nlink, fsize, nsize = field(4), field(6), field(11)
        name = bytes(b[o + 110:o + 110 + nsize - 1])
        if name == b"TRAILER!!!":
            break
        # an inode two entries share is a hard link inside the archive:
        # renumbering would split it (none in Kiln's .swu; a file can
        # still have nlink > 1 from the folder it was packed from)
        ino = field(0)
        if nlink > 1 and ino in seen:
            sys.exit("release-normalize: %s: %s is a hard link in the archive" % (path, name.decode()))
        seen.add(ino)
        n += 1
        b[o + 6:o + 14] = b"%08X" % n                    # c_ino
        b[o + 6 + 8 * 5:o + 14 + 8 * 5] = b"%08X" % epoch  # c_mtime
        data = (o + 110 + nsize + 3) & ~3
        o = (data + fsize + 3) & ~3
    with open(path + ".norm", "wb") as f:
        f.write(b)
    os.replace(path + ".norm", path)


def main():
    if len(sys.argv) < 3 or not sys.argv[1].isdigit():
        sys.exit(__doc__)
    epoch = int(sys.argv[1])
    for p in sys.argv[2:]:
        if p.endswith(".zip"):
            norm_zip(p, epoch)
        elif p.endswith(".swu"):
            norm_cpio(p, epoch)
        else:
            sys.exit("release-normalize: %s: neither .zip nor .swu" % p)


if __name__ == "__main__":
    main()
