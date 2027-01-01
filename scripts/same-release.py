#!/usr/bin/env python3
"""Do two stages of a release carry the same images?

  scripts/same-release.py [--times] STAGE-A STAGE-B

Compares every release file (kiln-os-*) of the two folders: its bytes, and
when they differ, what is in it, down to the files of the system image: zip,
.swu, tar, cpio, gzip, xz, a card image's partitions and ext4. A squashfs is
compared as a whole. Of each release file it says one of:

  ok    the same file, or the same content packed at another time
  time  the same content, but the clock of the build is in an image: the
        names and the times
  FAIL  another content, mode, owner or link, or a file that is missing: which

The ID in etc/kiln-content-id covers the bytes of every file, so a time
inside one of them (a cpio archive) changes it too: said as such, and no
FAIL of its own. The same for a SHA256SUMS inside an archive. The licences
file is only reported: it names the build's layers and commits.

Exit 1 when one is FAIL; with --times also when one is "time". Both stages
need the same version and Kiln commit.
"""
import datetime
import gzip
import hashlib
import io
import lzma
import os
import stat
import struct
import sys
import tarfile
import zipfile
import zlib

# PATH//PATH: a file in an archive or an image. Kinds of a difference:
PACKED = 'packed'	# the time a release's zip or .swu was made, its compression
TIME = 'time'	# a time in an image
CONTENT = 'content'
SHOWN = 8


def when(t):
    if not isinstance(t, int):
        return str(t)
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime('%F %T')


def cpio(data):
    """The members of a cpio archive (newc, or crc: a .swu)"""
    pos = 0
    while data[pos:pos + 6] in (b'070701', b'070702'):
        f = [int(data[pos + 6 + 8 * i:pos + 14 + 8 * i], 16) for i in range(13)]
        size, namesize = f[6], f[11]
        name = data[pos + 110:pos + 110 + namesize - 1].decode()
        start = (pos + 110 + namesize + 3) & ~3
        if name == 'TRAILER!!!':
            return
        # mode, owner, device; the time; not the inode's number
        yield name, (oct(f[1]), f[2], f[3], f[9], f[10]), f[5], data[start:start + size]
        pos = (start + size + 3) & ~3
    raise ValueError('not a whole cpio archive')


def tar(data):
    with tarfile.open(fileobj=io.BytesIO(data), mode='r:') as t:
        for m in t:
            yield (m.name, (m.type, oct(m.mode), m.uid, m.gid, m.linkname, m.devmajor, m.devminor),
                   int(m.mtime), t.extractfile(m).read() if m.isreg() else b'')


def zipped(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for i in z.infolist():
            yield i.filename, (oct(i.external_attr >> 16),), '%04d-%02d-%02d %02d:%02d:%02d' % i.date_time, z.read(i)


def partitions(data):
    """A card image's GPT partitions, as far as the file goes"""
    first, = struct.unpack_from('<Q', data, 512 + 72)
    count, size = struct.unpack_from('<II', data, 512 + 80)
    rest = bytearray(data[:first * 512 + count * size])
    for i in range(count):
        o = first * 512 + i * size
        if data[o:o + 16] == bytes(16):
            continue
        start, end = (512 * x for x in struct.unpack_from('<QQ', data, o + 32))
        yield data[o + 56:o + 128].decode('utf-16le').rstrip('\0'), (start, end), 0, data[start:end + 512]
    yield '(partition table)', (), 0, bytes(rest)


class Ext4:
    """The files of an ext4 file system: what Kiln's images have (extents,
    no journal, directories read as lists)"""

    # Superblock: mounted, written, checked, made, their high bytes, checksum
    CLOCK = ((0x2c, 8), (0x40, 4), (0x108, 4), (0x274, 4), (0x3fc, 4))

    def __init__(self, data):
        self.d = data
        sb = data[1024:2048]
        self.block = 1024 << struct.unpack_from('<I', sb, 0x18)[0]
        self.per_group, = struct.unpack_from('<I', sb, 0x28)
        self.isize, = struct.unpack_from('<H', sb, 0x58)
        incompat, = struct.unpack_from('<I', sb, 0x60)
        self.wide = bool(incompat & 0x80)
        self.desc = struct.unpack_from('<H', sb, 0xfe)[0] if self.wide else 32
        first, = struct.unpack_from('<I', sb, 0x14)
        self.gdt = (first + 1) * self.block

    def without_clock(self):
        sb = bytearray(self.d[1024:2048])
        for o, n in self.CLOCK:
            sb[o:o + n] = bytes(n)
        return sb

    def written(self):
        return struct.unpack_from('<I', self.d, 1024 + 0x30)[0]

    def inode(self, n):
        g, i = divmod(n - 1, self.per_group)
        o = self.gdt + g * self.desc
        table, = struct.unpack_from('<I', self.d, o + 8)
        if self.wide:
            table |= struct.unpack_from('<I', self.d, o + 0x28)[0] << 32
        o = table * self.block + i * self.isize
        return self.d[o:o + self.isize]

    def extents(self, node):
        magic, count, _, depth = struct.unpack_from('<HHHH', node)
        if magic != 0xf30a:
            raise ValueError('a file without extents')
        for i in range(count):
            e = node[12 + 12 * i:24 + 12 * i]
            if depth:
                lo, hi = struct.unpack_from('<IH', e, 4)
                o = (hi << 32 | lo) * self.block
                yield from self.extents(self.d[o:o + self.block])
            else:
                at, n, hi, lo = struct.unpack('<IHHI', e)
                if n <= 32768:	# more: reserved, reads as zeros
                    yield at, n, hi << 32 | lo

    def content(self, ino):
        size = struct.unpack_from('<I', ino, 4)[0] | struct.unpack_from('<I', ino, 0x6c)[0] << 32
        mode, = struct.unpack_from('<H', ino)
        if stat.S_ISLNK(mode) and size < 60:
            return ino[40:40 + size]
        out = bytearray(-(-size // self.block) * self.block)
        for at, n, start in self.extents(ino[40:100]):
            out[at * self.block:(at + n) * self.block] = self.d[start * self.block:(start + n) * self.block]
        return bytes(out[:size])

    def walk(self, n=2, path=''):
        ino = self.inode(n)
        mode, uid = struct.unpack_from('<HH', ino)
        gid, = struct.unpack_from('<H', ino, 0x18)
        mtime, = struct.unpack_from('<I', ino, 0x10)
        device = ino[40:48].hex() if stat.S_ISCHR(mode) or stat.S_ISBLK(mode) else ''
        data = self.content(ino) if stat.S_ISREG(mode) or stat.S_ISLNK(mode) else b''
        yield path or '.', (oct(mode), uid, gid, device), mtime, data
        if not stat.S_ISDIR(mode):
            return
        raw, o = self.content(ino), 0
        while o < len(raw):
            child, length, chars, kind = struct.unpack_from('<IHBB', raw, o)
            name = raw[o + 8:o + 8 + chars].decode()
            if child and kind != 0xde and name not in ('.', '..'):
                yield from self.walk(child, (path + '/' if path else '') + name)
            o += length


def kind_of(data):
    if data[:4] == b'PK\3\4':
        return 'zip'
    if data[:6] in (b'070701', b'070702'):
        return 'cpio'
    if data[:3] == b'\x1f\x8b\x08':
        return 'gzip'
    if data[:6] == b'\xfd7zXZ\0':
        return 'xz'
    if data[257:262] == b'ustar':
        return 'tar'
    if data[512:520] == b'EFI PART':
        return 'card'
    if data[1080:1082] == b'\x53\xef':
        return 'ext4'
    return ''


def members(kind, data):
    """{name: (mode and so on, time, bytes)} of an archive or an image"""
    if kind == 'gzip':
        return {'': ((), struct.unpack_from('<I', data, 4)[0], gzip.decompress(data))}
    if kind == 'xz':
        return {'': ((), 0, lzma.decompress(data))}
    read = {'zip': zipped, 'cpio': cpio, 'tar': tar, 'card': partitions,
            'ext4': lambda d: Ext4(d).walk()}[kind]
    return {name: rest for name, *rest in read(data)}


def diff(path, a, b, own=PACKED):
    """[(path, kind, what)] of the differences of two files. own: what a time
    is in this archive: PACKED in a release's own zip or .swu, TIME further in"""
    if a == b:
        return []
    other = [(path, CONTENT, '%s, %s' % tuple(hashlib.sha256(x).hexdigest()[:16] for x in (a, b)))]
    kind = kind_of(a)
    if not kind or kind != kind_of(b):
        return other
    if kind not in ('zip', 'cpio', 'gzip', 'xz'):
        own = TIME
    out = []
    try:
        if kind == 'ext4':
            x, y = Ext4(a), Ext4(b)
            if x.without_clock() == y.without_clock():
                if x.written() != y.written():
                    out.append((path + '//(superblock)', TIME, '%s, %s' % (when(x.written()), when(y.written()))))
                if a[:1024] == b[:1024] and a[2048:] == b[2048:]:
                    return out
        one, two = members(kind, a), members(kind, b)
    except (ValueError, KeyError, struct.error, EOFError, OSError, UnicodeDecodeError, zlib.error,
            lzma.LZMAError, tarfile.TarError, zipfile.BadZipFile) as e:
        return [(path, CONTENT, 'differs, and is not readable as %s: %s' % (kind, e))]
    for name in sorted(one.keys() | two.keys()):
        at = path + '//' + name if name else path
        if name not in one or name not in two:
            out.append((at, CONTENT, 'only in ' + ('the first' if name in one else 'the second')))
            continue
        (meta1, time1, data1), (meta2, time2, data2) = one[name], two[name]
        if meta1 != meta2:
            out.append((at, CONTENT, 'mode, owner or link: %s, %s' % (meta1, meta2)))
        if time1 != time2:
            out.append((at, own, '%s, %s' % (when(time1), when(time2))))
        # inside a zip or .swu another zip is packed by the release too
        inner = own if kind in ('zip', 'gzip', 'xz') or kind_of(data1) == 'zip' else TIME
        out += diff(at, data1, data2, inner)
    return out or [(path, own, 'the same files, packed differently')]


def follow(found):
    """The differences without those that only follow from others: SHA256SUMS,
    and the content ID of an image with a time inside one of its files"""
    real = []
    for path, kind, what in found:
        top, _, name = path.rpartition('//')
        bytes_only = kind == CONTENT and not what.startswith(('only in', 'mode,'))
        if bytes_only and name.rsplit('/', 1)[-1] == 'SHA256SUMS':
            kind, what = PACKED, 'lists them'
        elif bytes_only and name.removeprefix('./') == 'etc/kiln-content-id':
            inside = [k for p, k, _ in found if p.startswith(top + '//') and '//' in p[len(top) + 2:]]
            if inside and CONTENT not in inside:
                kind, what = TIME, 'follows from the times inside the files'
        real.append((path, kind, what))
    return real


def main(argv):
    times = '--times' in argv
    argv = [a for a in argv if a != '--times']
    if len(argv) != 2 or argv[0].startswith('-'):
        sys.exit(__doc__)
    a, b = argv
    names = [{f for f in os.listdir(d) if f.startswith('kiln-os-')} for d in (a, b)]
    if not names[0]:
        sys.exit('same-release: no release files in ' + a)
    bad = clock = 0
    for f in sorted(names[0] | names[1]):
        if f not in names[0] or f not in names[1]:
            print('FAIL %s: only in %s' % (f, a if f in names[0] else b))
            bad += 1
            continue
        one, two = (open(os.path.join(d, f), 'rb').read() for d in (a, b))
        if one == two:
            print('ok   %s: the same file' % f)
            continue
        if f.endswith('-licenses.tar.gz'):
            print('note %s: differs (it names the layers)' % f)
            continue
        found = follow(diff(f, one, two))
        by = {k: [(p, w) for p, kind, w in found if kind == k] for k in (CONTENT, TIME, PACKED)}
        if by[CONTENT]:
            bad += 1
            print('FAIL %s: another content' % f)
        elif by[TIME]:
            clock += 1
            print('time %s: the same content, other times in the image' % f)
        else:
            print('ok   %s: the same content, packed at another time' % f)
        for k in (CONTENT, TIME):
            for p, w in by[k][:SHOWN]:
                print('       %s: %s' % (p.split('//', 1)[-1] if '//' in p else p, w))
            if len(by[k]) > SHOWN:
                print('       and %d more' % (len(by[k]) - SHOWN))
    print('same-release: %s%s' % ('FAIL (%d)' % bad if bad else 'FAIL' if times and clock else 'PASS',
                                  ', other times in %d files' % clock if clock else ''))
    return 1 if bad or times and clock else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
