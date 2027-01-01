#!/usr/bin/env python3
"""scripts/same-release.py on small made-up stages: a time alone is told
apart from another content, in every kind of file a release has.

usage: python3 check/test_same_release.py   (mke2fs for the ext4 cases)
"""
import gzip
import io
import lzma
import os
import pathlib
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile

TOOL = pathlib.Path(__file__).resolve().parent.parent / 'scripts' / 'same-release.py'
MKE2FS = shutil.which('mke2fs', path=os.environ.get('PATH', '') + ':/sbin:/usr/sbin')
NAME = 'kiln-os-v1.0.0-'


def cpio(files):
    out = b''
    for name, mode, mtime, data in [*files, ('TRAILER!!!', 0, 0, b'')]:
        n = name.encode() + b'\0'
        out += b'070701' + b''.join(b'%08X' % x for x in (
            1, mode, 0, 0, 1, mtime, len(data), 0, 0, 0, 0, len(n), 0)) + n
        out += bytes(-len(out) % 4) + data
        out += bytes(-len(out) % 4)
    return out


def tar(files):
    f = io.BytesIO()
    with tarfile.open(fileobj=f, mode='w', format=tarfile.USTAR_FORMAT) as t:
        for name, mode, mtime, data in files:
            i = tarfile.TarInfo(name)
            i.mode, i.mtime, i.size = mode, mtime, len(data)
            t.addfile(i, io.BytesIO(data))
    return f.getvalue()


def zipped(files, year=2026):
    f = io.BytesIO()
    with zipfile.ZipFile(f, 'w') as z:
        for name, data in files:
            z.writestr(zipfile.ZipInfo(name, (year, 1, 1, 0, 0, 0)), data)
    return f.getvalue()


def ext4(files, now, folder_time=1000):
    """An image of these files, made at the time now"""
    with tempfile.TemporaryDirectory() as d:
        root = pathlib.Path(d, 'root')
        for name, mode, mtime, data in files:
            p = root / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data)
            p.chmod(mode)
            os.utime(p, (mtime, mtime))
        os.symlink('file', root / 'link')
        for p in [root / 'link', *(x for x in root.rglob('*') if x.is_dir()), root]:
            os.utime(p, (folder_time, folder_time), follow_symlinks=False)
        u = '4b494c4e-524f-4f54-8000-4b494c4e0000'
        subprocess.run([MKE2FS, '-q', '-t', 'ext4', '-O', '^has_journal', '-U', u, '-E', 'hash_seed=' + u,
                        '-d', root, d + '/img', '8M'], check=True, capture_output=True,
                       env={**os.environ, 'SOURCE_DATE_EPOCH': '2000'})
        image = bytearray(pathlib.Path(d, 'img').read_bytes())
    # what e2fsck writes at the end: written, checked (and a checksum)
    struct.pack_into('<I', image, 1024 + 0x30, now)
    struct.pack_into('<I', image, 1024 + 0x40, now)
    struct.pack_into('<I', image, 1024 + 0x3fc, now ^ 0xffff)
    return bytes(image)


def card(part):
    """A disk image with a GPT of one partition at 1 MiB"""
    top = bytearray(1 << 20)
    top[512:520] = b'EFI PART'
    struct.pack_into('<Q', top, 512 + 72, 2)
    struct.pack_into('<II', top, 512 + 80, 128, 128)
    struct.pack_into('<16s16sQQQ', top, 1024, b'x' * 16, b'y' * 16, 2048, 2047 + len(part) // 512, 0)
    top[1024 + 56:1024 + 68] = 'rootfs'.encode('utf-16le')
    return bytes(top) + part


def system(ram=5, data=b'hello', mode=0o644, ident=b'1' * 16):
    return [('etc/file', mode, 1000, data), ('etc/kiln-content-id', 0o644, 1000, ident),
            ('usr/ram.cpio.gz', 0o644, 1000,
             gzip.compress(cpio([('dev', 0o40755, ram, b''), ('init', 0o100755, 5, b'sh')]), mtime=0))]


class Same(unittest.TestCase):
    def run_(self, name, a, b, *opt):
        with tempfile.TemporaryDirectory() as d:
            for s, data in (('a', a), ('b', b)):
                os.mkdir(f'{d}/{s}')
                pathlib.Path(d, s, NAME + 'same').write_bytes(b'same')
                if data is not None:
                    pathlib.Path(d, s, NAME + name).write_bytes(data)
            r = subprocess.run([sys.executable, '-I', TOOL, *opt, d + '/a', d + '/b'],
                               capture_output=True, text=True, check=False)
        self.assertEqual(r.stderr, '')
        line = next(x for x in r.stdout.splitlines() if NAME + name in x)
        return line.split()[0], r.returncode, r.stdout

    def is_(self, want, name, a, b):
        got, rc, out = self.run_(name, a, b)
        self.assertEqual((got, rc), (want, int(want == 'FAIL')), out)
        # a time in an image fails --times, one around it doesn't
        self.assertEqual(self.run_(name, a, b, '--times')[1], int(want in ('FAIL', 'time')), out)
        return out

    def test_zip(self):
        one = zipped([('x/rootfs.squashfs', b'hsqs1'), ('x/SHA256SUMS', b'1')])
        self.is_('ok', 'install.zip', one, one)
        self.is_('ok', 'install.zip', one, zipped([('x/rootfs.squashfs', b'hsqs1'), ('x/SHA256SUMS', b'2')], 2027))
        out = self.is_('FAIL', 'install.zip', one, zipped([('x/rootfs.squashfs', b'hsqs2'), ('x/SHA256SUMS', b'2')]))
        self.assertIn('x/rootfs.squashfs: ', out)
        self.is_('FAIL', 'install.zip', one, zipped([('x/rootfs.squashfs', b'hsqs1')]))
        self.is_('FAIL', 'install.zip', one, None)
        # a broken archive is no reason to pass
        self.is_('FAIL', 'install.zip', one, b'PK\3\4' + one[10:40])

    def test_swu(self):
        def swu(t, image=b'hsqs1'):
            return cpio([('sw-description', 0o100644, t, b'version'), ('rootfs.squashfs', 0o100644, t, image)])
        self.is_('ok', 'update.swu', swu(5), swu(6))
        self.is_('FAIL', 'update.swu', swu(5), swu(5, b'hsqs2'))

    def test_tar(self):
        def update(t, **kw):
            files = [(n, m, t if n.endswith('-id') else o, d) for n, m, o, d in system(**kw)]
            return tar([('rootfs.tar.gz', 0o644, 7, gzip.compress(tar(files), mtime=0))])
        out = self.is_('time', 'update.tar', update(5), update(6))
        self.assertIn('rootfs.tar.gz//etc/kiln-content-id: 1970-01-01 00:00:05', out)
        self.is_('FAIL', 'update.tar', update(5), update(5, mode=0o600))
        # another ID with nothing to explain it
        self.is_('FAIL', 'update.tar', update(5), update(6, ident=b'2' * 16))

    @unittest.skipUnless(MKE2FS, 'no mke2fs')
    def test_ext4(self):
        one = ext4(system(), 5000)
        for wrap, name in ((lzma.compress, 'update.ext4.xz'), (lambda x: lzma.compress(card(x)), 'install.img.xz')):
            out = self.is_('time', name, wrap(one), wrap(ext4(system(), 6000)))
            self.assertIn('(superblock): 1970-01-01 01:23:20', out)
            out = self.is_('time', name, wrap(one), wrap(ext4(system(ram=6, ident=b'2' * 16), 5000)))
            self.assertIn('usr/ram.cpio.gz//dev: ', out)
            self.assertIn('etc/kiln-content-id: follows', out)
            self.is_('time', name, wrap(one), wrap(ext4(system(), 5000, 1001)))
            self.is_('FAIL', name, wrap(one), wrap(ext4(system(data=b'hallo'), 5000)))
            self.is_('FAIL', name, wrap(one), wrap(ext4(system(mode=0o755), 5000)))
            self.is_('FAIL', name, wrap(one), wrap(ext4(system(ram=6, data=b'hallo', ident=b'2' * 16), 5000)))
            self.is_('FAIL', name, wrap(one), wrap(ext4(system()[:2], 5000)))

    def test_licences(self):
        got, rc, _ = self.run_('licenses.tar.gz', b'1', b'2')
        self.assertEqual((got, rc), ('note', 0))


if __name__ == '__main__':
    unittest.main()
