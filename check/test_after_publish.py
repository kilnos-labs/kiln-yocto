#!/usr/bin/env python3
"""scripts/after-publish.sh with made-up local repositories, no network.

usage: python3 check/test_after_publish.py
"""
import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

TOP = pathlib.Path(__file__).resolve().parent.parent
OLD = 'b' * 40
ENV = {**os.environ, 'GIT_CONFIG_GLOBAL': os.devnull, 'GIT_CONFIG_SYSTEM': os.devnull,
       **{f'GIT_{w}_{k}': v for w in ('AUTHOR', 'COMMITTER') for k, v in (('NAME', 'T'), ('EMAIL', 't@example.org'))}}
CHECK = '''# Move both together.
jobs:
  check:
    uses: kilnos-labs/kiln-yocto/.github/workflows/printer-repo.yml@%s
    with:
      kiln-yocto: %s
      machines: ad5x
'''


def sh(cwd, *cmd):
    return subprocess.run(cmd, cwd=cwd, env=ENV, check=True, capture_output=True, text=True).stdout.strip()


def commit(repo, files, text='x'):
    for name, data in files.items():
        (repo / name).parent.mkdir(parents=True, exist_ok=True)
        (repo / name).write_text(data)
    sh(repo, 'git', 'add', '-A')
    sh(repo, 'git', 'commit', '-q', '-m', text)
    return sh(repo, 'git', 'rev-parse', 'HEAD')


class AfterPublish(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.t)
        for n in ('os', 'yocto'):
            sh(self.t, 'git', 'init', '-q', '-b', 'main', n)
            sh(self.t / n, 'git', 'config', 'uploadpack.allowFilter', 'true')
            sh(self.t / n, 'git', 'config', 'uploadpack.allowAnySHA1InWant', 'true')
        self.os, self.yocto = self.t / 'os', self.t / 'yocto'
        self.names = re.findall(r'(?m)^  ([a-z0-9-]+):$', (TOP / 'kas/printers.yml').read_text())
        commit(self.os, {'README': 'x'})
        sh(self.os, 'git', 'tag', 'v1.3.1')
        sh(self.os, 'git', 'switch', '-q', '-c', 'development')
        self.pins = {n: f'{i:039x}c' for i, n in enumerate(self.names, 1)}
        self.rc = commit(self.os, {'tools/printer_repos.py': '', 'tools/printer-repos.toml': self.toml()})
        sh(self.os, 'git', 'tag', '-a', '-m', 'x', 'v1.4.0-rc.1')
        for n in ('kas/common.yml', 'kas/printers.yml', 'scripts/pins.py', 'scripts/after-publish.sh',
                  '.github/workflows/printer-repo.yml'):
            (self.yocto / n).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(TOP / n, self.yocto / n)
        commit(self.yocto, {})
        for n in self.names:
            sh(self.t, 'git', 'init', '-q', f'repos/{n}')
            commit(self.t / 'repos' / n, {'.github/workflows/check.yml': CHECK % ('0' * 40, '0' * 40)})

    def toml(self, **pins):
        return ''.join(f'[repos.{n}]\nurl = "https://github.com/kilnos-labs/{n}"\ncommit = "{c}"\n'
                       for n, c in {**self.pins, **pins}.items())

    def run_(self, *args):
        r = subprocess.run(['scripts/after-publish.sh', *args], cwd=self.yocto, capture_output=True, text=True,
                           check=False, env={**ENV, 'KILN_OS_URL': f'file://{self.os}', 'KILN_YOCTO_URL': f'file://{self.yocto}'})
        return r.returncode, r.stdout + r.stderr

    def refused(self, why, *args):
        rc, out = self.run_(*args)
        self.assertEqual(rc, 1, out)
        self.assertIn(why, out)
        self.assertEqual(sh(self.yocto, 'git', 'status', '--porcelain'), '', out)

    def pinned(self, *files):
        return dict(line.split()[::3] for line in sh(self.yocto, 'scripts/pins.py', ':'.join(files)).splitlines())

    def test_all(self):
        folder = str(self.t / 'repos')
        # too early, and wrong versions
        self.refused('pins no printer', 'printers', folder)
        self.refused('published?', 'kiln-os', 'v1.4.0-rc.2')
        self.refused('no tools/printer-repos.toml', 'kiln-os', 'v1.3.1')
        # a release built from other commits than the public one names
        bad = 'overrides:\n  repos:\n    %s:\n      commit: %s\n' % (self.names[0], OLD)
        commit(self.yocto, {'kas/release-v1.4.0-rc.1.yml': 'header:\n  version: 23\n' + bad})
        self.refused('which it was built from', 'kiln-os', 'v1.4.0-rc.1')
        sh(self.yocto, 'git', 'rm', '-q', 'kas/release-v1.4.0-rc.1.yml')
        commit(self.yocto, {})

        rc, out = self.run_('kiln-os', 'v1.4.0-rc.1')
        self.assertEqual(rc, 0, out)
        have = self.pinned('kas/common.yml')
        self.assertEqual(have['kiln-os'], self.rc)
        self.assertEqual({n: have[n] for n in self.names}, self.pins)
        text = (self.yocto / 'kas/common.yml').read_text()
        self.assertIn('branch: development', text)
        self.assertIn('# Kiln OS v1.4.0-rc.1,', text)
        self.assertEqual(sh(self.yocto, 'git', 'diff', '--name-only').split(), ['kas/common.yml', 'kas/printers.yml'])
        # not merged yet: the printers' checks can't move
        self.assertEqual(self.run_('printers', folder)[0], 1)
        main = commit(self.yocto, {})

        rc, out = self.run_('printers', folder)
        self.assertEqual(rc, 0, out)
        for n in self.names:
            self.assertEqual((self.t / 'repos' / n / '.github/workflows/check.yml').read_text(), CHECK % (main, main))
            self.assertEqual(sh(self.t / 'repos' / n, 'git', 'diff', '--name-only'), '.github/workflows/check.yml')
            commit(self.t / 'repos' / n, {})
        # one clone that isn't as expected: none is touched
        last = self.t / 'repos' / self.names[-1]
        commit(last, {'.github/workflows/check.yml': CHECK % ('main', main)})
        commit(self.yocto, {'more': 'x'})
        rc, out = self.run_('printers', folder)
        self.assertEqual(rc, 1, out)
        for n in self.names:
            self.assertEqual(sh(self.t / 'repos' / n, 'git', 'status', '--porcelain'), '')

        # the stable release, on main
        sh(self.os, 'git', 'switch', '-q', 'main')
        self.pins[self.names[0]] = 'a' * 40
        stable = commit(self.os, {'tools/printer_repos.py': '', 'tools/printer-repos.toml': self.toml()})
        sh(self.os, 'git', 'tag', 'v1.4.0')
        rc, out = self.run_('kiln-os', 'v1.4.0')
        self.assertEqual(rc, 0, out)
        have = self.pinned('kas/common.yml')
        self.assertEqual((have['kiln-os'], have[self.names[0]]), (stable, 'a' * 40))
        self.assertIn('branch: main', (self.yocto / 'kas/common.yml').read_text())


if __name__ == '__main__':
    unittest.main()
