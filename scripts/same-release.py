#!/usr/bin/env python3
"""Do two stages of a release carry the same images?

  scripts/same-release.py STAGE-A STAGE-B

Compares every release file (kiln-os-*) of the two folders: its bytes, and for
a zip, a .swu and a .tar what is in it, file by file, also a zip in a zip. The
archives themselves have the time they were made in them, the images have not.
The licences file is only reported: it names the build's layers and commits.
So is a SHA256SUMS inside an archive: it can list a zip with its time in it.
Exit 0 when every other file has the same content, 1 when one differs or is
missing. Both stages need the same version and Kiln commit.
"""
import hashlib
import io
import os
import sys
import tarfile
import zipfile


def cpio(data):
    """The members of a .swu (cpio newc, or crc)"""
    pos = 0
    while data[pos:pos + 6] in (b'070701', b'070702'):
        f = [int(data[pos + 6 + 8 * i:pos + 14 + 8 * i], 16) for i in range(13)]
        size, namesize = f[6], f[11]
        name = data[pos + 110:pos + 110 + namesize - 1].decode()
        start = (pos + 110 + namesize + 3) & ~3
        if name == 'TRAILER!!!':
            return
        yield name, data[start:start + size]
        pos = (start + size + 3) & ~3
    raise ValueError('not a whole cpio archive')


def content(name, data):
    """{path in the file: sha256}, the file itself when it isn't an archive"""
    if name.endswith('.zip'):
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            members = [(i.filename, z.read(i)) for i in z.infolist() if not i.is_dir()]
    elif name.endswith('.swu'):
        members = list(cpio(data))
    elif name.endswith(('.tar', '.tgz')):
        with tarfile.open(fileobj=io.BytesIO(data)) as t:
            members = [(m.name, t.extractfile(m).read()) for m in t if m.isfile()]
    else:
        return {name: hashlib.sha256(data).hexdigest()}
    return {name + '/' + k: h for n, d in members for k, h in content(n, d).items()}


def main(a, b):
    names = [{f for f in os.listdir(d) if f.startswith('kiln-os-')} for d in (a, b)]
    if not names[0]:
        sys.exit('same-release: no release files in ' + a)
    bad = 0
    for f in sorted(names[0] | names[1]):
        if f not in names[0] or f not in names[1]:
            print('FAIL %s: only in %s' % (f, a if f in names[0] else b))
            bad += 1
            continue
        one, two = (open(os.path.join(d, f), 'rb').read() for d in (a, b))
        if one == two:
            print('ok   %s: the same file' % f)
        elif f.endswith('-licenses.tar.gz'):
            print('note %s: differs (it names the layers)' % f)
        else:
            x, y = content(f, one), content(f, two)
            diff = sorted(k for k in x.keys() | y.keys() if x.get(k) != y.get(k))
            sums = [k for k in diff if k.endswith('/SHA256SUMS') and k in x and k in y]
            diff = [k for k in diff if k not in sums]
            for k in sums:
                print('note %s: differs' % k)
            for k in diff:
                print('FAIL %s: %s, %s' % (k, x.get(k, 'missing')[:16], y.get(k, 'missing')[:16]))
            bad += bool(diff)
            if not diff:
                print('ok   %s: the same %d files in it' % (f, len(x) - len(sums)))
    print('same-release: ' + ('FAIL (%d)' % bad if bad else 'PASS'))
    return 1 if bad else 0


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
