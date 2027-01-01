#!/usr/bin/env python3
"""Parse-level checks of one printer repository (meta-ad5x, kiln-x2600 ...).

  check/printer-repo.py --name meta-creator5 --repo DIR --kiln-os DIR
                        [--repos DIR] [--base REV] [--strict]

Reads files only: no build, no network, nothing is written outside a
temporary folder. check/printer-repo.sh runs it after kas has fetched the
pinned repositories; the pull request check of every printer repository
calls that (.github/workflows/printer-repo.yml).

  --name     the repository's name in kiln-os's tools/printer-repos.toml
  --repo     its checkout (default: the current folder)
  --kiln-os  a checkout of kiln-os at the commit kas/common.yml pins
  --repos    a folder with the checkouts of all printer repositories, this
             one included (kas/printers.yml): layer-scope.py gets them all.
             Without it layer-scope is not run
  --base     a commit: lines added since then must not hold a private
             network address. Without it such addresses are only listed
  --strict   exit 1 on findings, and when a tool a check needs is missing

What it checks:
  files      kiln-os/ holds only paths the repository may bring
             (printer-repos.toml), plain files and links, and none that
             kiln-os has itself once the repository is in use there
  dates      a boot-date file in kiln-os/ fits the sources it is for, so
             printers see a changed boot loader or boot image (kiln-os's
             tools/boot_dates.py check)
  binaries   no programs, archives, images of file systems or firmware.
             Allowed: pictures, Kiln's screens (*.raw.gz of pixels) and the
             Klipper firmware Kiln built, under kiln-os/klipper/mcu-firmware
             with its SHA256SUMS. No file above 2 MiB
  secrets    no tokens, private keys or password hashes
  addresses  no private network address in added lines (use <printer-ip>
             or 192.0.2.x in examples)
  syntax     shell (shellcheck, errors only), Python, JSON, YAML, TOML,
             Klipper config files and their macros (Jinja2), and an
             Upstream-Status line in a layer's patches
  layers     check/layer-scope.py --strict on all layers
"""
import argparse
import configparser
import glob
import gzip
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import warnings

MANIFEST = 'tools/printer-repos.toml'
FOLDER = 'kiln-os/'
MAX_BYTES = 2 * 1024 * 1024
PICTURES = ((b'\x89PNG\r\n\x1a\n', 'PNG'), (b'\xff\xd8\xff', 'JPEG'), (b'GIF8', 'GIF'), (b'BM', 'BMP'))
# What a repository must not carry, by the file's first bytes
REFUSED = ((b'\x7fELF', 'ELF program or library'), (b'\x27\x05\x19\x56', 'U-Boot image'),
           (b'ANDROID!', 'Android boot image'), (b'hsqs', 'squashfs image'), (b'PK\x03\x04', 'zip archive'),
           (b'7z\xbc\xaf\x27\x1c', '7z archive'), (b'\xfd7zXZ\x00', 'xz data'), (b'\x28\xb5\x2f\xfd', 'zstd data'),
           (b'BZh', 'bzip2 data'), (b'\x1f\x8b', 'gzip data'), (b'!<arch>\n', 'ar archive'),
           (b'\xd0\x0d\xfe\xed', 'device tree blob'), (b'070701', 'cpio archive'), (b'Rar!', 'rar archive'),
           (b'\xca\xfe\xba\xbe', 'Java class or Mach-O'), (b'MZ', 'Windows program'))
FIRMWARE_EXT = ('.bin', '.hex', '.uf2', '.elf', '.img', '.fw', '.tft', '.swu', '.ko', '.so', '.a', '.o', '.dtb',
                '.pyc', '.exe', '.dll')
FIRMWARE_DIR = FOLDER + 'klipper/mcu-firmware/'
SECRETS = (
    (r'(?:ghp_|gho_|ghu_|ghs_|ghr_|github_pat_)[A-Za-z0-9_]{20,}', 'GitHub token'),
    (r'-----BEGIN [A-Z ]*PRIVATE KEY-----', 'private key'),
    (r'\b(?:GITEA|GITHUB|GH|DISCORD|TS|TAILSCALE)_(?:TOKEN|AUTHKEY)\s*[=:]\s*[\'"]?[A-Za-z0-9._-]{16,}', 'token'),
    (r'Authorization:\s*(?:token|Bearer)\s+[A-Za-z0-9._-]{20,}', 'token'),
    (r'\b[MN][A-Za-z\d]{23,25}\.[\w-]{6}\.[\w-]{27,}', 'Discord token'),
    (r'\bAKIA[0-9A-Z]{16}\b', 'AWS key'),
    (r'\bxox[baprs]-[A-Za-z0-9-]{10,}', 'Slack token'),
    (r'\btskey-[a-z]+-[A-Za-z0-9]{8,}', 'Tailscale key'),
    (r'^[a-z_][a-z0-9_-]*:\$(?:1|2[aby]|5|6|y)\$[^:]+:', 'password hash'),
)
# 10/8, 172.16/12, 192.168/16, 100.64/10; not QEMU's own 10.0.2.x
ADDRESS = re.compile(r'(?<![\d.])(?!10\.0\.2\.)(?:10\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])|192\.168'
                     r'|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7]))\.\d{1,3}\.\d{1,3}(?![\d.])')
# Bytes no text file has (tab, line ends, form feed and escape are text)
CONTROL = re.compile(rb'[\x00-\x08\x0b\x0e-\x1a\x1c-\x1f]')
KLIPPER_SECTION = re.compile(r'^\[(?:mcu|printer|include|gcode_macro|stepper_[a-z0-9]+|extruder)\b', re.M)


class Report:
    def __init__(self):
        self.part, self.findings, self.missing, self.count = None, 0, [], 0

    def begin(self, part):
        self.end()
        self.part, self.count = part, 0
        print('\n' + part)

    def end(self):
        if self.part and not self.count:
            print('  ok')

    def bad(self, text):
        self.findings += 1
        self.count += 1
        print('  ' + text)

    def note(self, text):
        self.count += 1
        print('  note: ' + text)

    def tool(self, text):
        self.missing.append(text)
        self.count += 1
        print('  not checked: ' + text)


def git(repo, *args):
    return subprocess.run(['git', '-C', repo, *args], capture_output=True, check=False)


def files_of(repo):
    """{path: git mode} of the checkout's files (without git: what is there)"""
    r = git(repo, 'ls-files', '-s', '-z')
    if r.returncode == 0 and r.stdout:
        out = {}
        for e in r.stdout.decode('utf-8', 'surrogateescape').split('\0')[:-1]:
            meta, path = e.split('\t', 1)
            out[path] = meta.split()[0]
        return out
    out = {}
    for d, dirs, names in os.walk(repo):
        dirs[:] = [x for x in dirs if x != '.git']
        for n in names:
            p = os.path.join(d, n)
            out[os.path.relpath(p, repo)] = ('120000' if os.path.islink(p) else
                                             '100755' if os.access(p, os.X_OK) else '100644')
    return out


def path_re(pattern):
    """A paths entry of printer-repos.toml: "dir/" everything below, "*" part of one name"""
    rx = re.escape(pattern).replace(r'\*', '[^/]*')
    return re.compile(rx + ('.+' if pattern.endswith('/') else ''))


def check_files(rep, name, repo, files, kiln_os):
    rep.begin('files: %s as %s allows them' % (FOLDER, MANIFEST))
    for must in ('README.md', 'LICENSE'):
        if must not in files:
            rep.bad('%s: missing' % must)
    if not any(re.fullmatch(r'meta-[^/]+/conf/layer\.conf', p) for p in files):
        rep.bad('no layer (meta-*/conf/layer.conf)')
    for p, mode in sorted(files.items()):
        if mode not in ('100644', '100755', '120000'):
            rep.bad('%s: mode %s, only files and links (no submodules)' % (p, mode))
    if any(p.startswith('kas/') for p in files):
        rep.note("kas/: no build reads it. The kas files of every printer are in kiln-yocto's kas/")
    own = sorted(p[len(FOLDER):] for p in files if p.startswith(FOLDER))
    try:
        with open(os.path.join(kiln_os, MANIFEST), 'rb') as f:
            entry = tomllib.load(f)['repos'].get(name)
    except FileNotFoundError:
        rep.bad('%s is not in this kiln-os: it is older than the printers\' repositories' % MANIFEST)
        return
    except (tomllib.TOMLDecodeError, KeyError) as e:
        rep.bad('%s: %s' % (MANIFEST, e))
        return
    if entry is None:
        if own:
            rep.bad('%s has no [repos.%s]: %d files in %s that nothing uses' % (MANIFEST, name, len(own), FOLDER))
        else:
            rep.note('%s has no [repos.%s], and there is no %s here' % (MANIFEST, name, FOLDER))
        return
    used = bool(entry.get('commit'))
    if not own:
        (rep.bad if used else rep.note)('no %s here%s' % (FOLDER, '' if used else ' yet'))
        return
    allowed = [path_re(p) for p in entry.get('paths', [])]
    twice = []
    for p in own:
        if not any(a.fullmatch(p) for a in allowed):
            rep.bad('%s%s: not one of its paths in %s' % (FOLDER, p, MANIFEST))
        elif os.path.lexists(os.path.join(kiln_os, p)):
            twice.append(p)
    if twice and used:
        for p in twice:
            rep.bad('%s%s: kiln-os has this file too' % (FOLDER, p))
    elif twice:
        rep.note('%d of %d files are in kiln-os too: it does not use this repository yet (no commit in %s)'
                 % (len(twice), len(own), MANIFEST))
    print('  %d files in %s, %s' % (len(own), FOLDER, 'used by kiln-os at ' + entry['commit'][:12] if used
                                      else 'not used by kiln-os yet'))
    rep.count += 1


def check_dates(rep, repo, files, kiln_os):
    dates = [p for p in files if p.startswith(FOLDER) and os.path.basename(p) == 'boot-date']
    if not dates:
        return
    rep.begin('dates: the boot-date files fit their sources')
    tool = os.path.join(kiln_os, 'tools', 'boot_dates.py')
    if not os.path.isfile(tool):
        rep.bad('%s is not in this kiln-os' % os.path.relpath(tool, kiln_os))
        return
    r = subprocess.run([sys.executable, '-I', tool, 'check', '--tree', os.path.join(repo, FOLDER)],
                       capture_output=True, text=True, check=False)
    for line in r.stdout.splitlines():
        print('  ' + line)
        rep.count += 1
    if r.returncode:
        for line in r.stderr.splitlines() or ['boot_dates.py failed']:
            rep.bad(line)


def sha256sums(path):
    """{file name: sha256} of a SHA256SUMS file, {} without one"""
    out = {}
    try:
        with open(path, encoding='utf-8') as f:
            for line in f:
                m = re.fullmatch(r'([0-9a-f]{64})[ \t]+\*?(\S+)\s*', line)
                if m:
                    out[os.path.basename(m.group(2))] = m.group(1)
    except OSError:
        pass
    return out


def kind(head):
    return next((what for magic, what in REFUSED if head.startswith(magic)), None)


def check_binaries(rep, repo, files):
    """Returns the text files: {path: text}"""
    rep.begin('binaries: no programs, archives, images or firmware but Kiln\'s own')
    texts = {}
    for p, mode in sorted(files.items()):
        full = os.path.join(repo, p)
        if mode == '120000' or not os.path.isfile(full):
            continue
        with open(full, 'rb') as f:
            data = f.read()
        if len(data) > MAX_BYTES:
            rep.bad('%s: %d bytes, above %d' % (p, len(data), MAX_BYTES))
        try:
            text = None if CONTROL.search(data) else data.decode('utf-8')
        except UnicodeDecodeError:
            text = None
        low = p.lower()
        if low.endswith(FIRMWARE_EXT):
            sums = sha256sums(os.path.join(os.path.dirname(full), 'SHA256SUMS'))
            if not p.startswith(FIRMWARE_DIR):
                rep.bad('%s: a firmware or program file outside %s' % (p, FIRMWARE_DIR))
            elif sums.get(os.path.basename(p)) != hashlib.sha256(data).hexdigest():
                rep.bad('%s: not as in the SHA256SUMS beside it' % p)
            continue
        if text is not None:
            texts[p] = text
            continue
        if any(data.startswith(m) for m, _ in PICTURES):
            continue
        if low.endswith('.raw.gz') and data.startswith(b'\x1f\x8b'):
            try:
                with gzip.open(full) as f:
                    inner = f.read(64)
            except (OSError, EOFError) as e:
                rep.bad('%s: %s' % (p, e))
                continue
            if kind(inner):
                rep.bad('%s: %s inside' % (p, kind(inner)))
            continue
        rep.bad('%s: binary file (%s)' % (p, kind(data) or 'unknown kind'))
    return texts


def added_lines(repo, base):
    """{path: {line number}} of lines added since base"""
    r = git(repo, 'diff', '-U0', '--no-color', '--no-renames', base, 'HEAD', '--')
    if r.returncode:
        return None
    out, path = {}, None
    for line in r.stdout.decode('utf-8', 'replace').split('\n'):
        if line.startswith('+++ '):
            path = line[6:] if line.startswith('+++ b/') else None
        elif line.startswith('@@') and path:
            m = re.match(r'@@ -\S+ \+(\d+)(?:,(\d+))?', line)
            start, n = int(m.group(1)), int(m.group(2) or 1)
            out.setdefault(path, set()).update(range(start, start + n))
    return out


def check_secrets(rep, repo, texts, base):
    rep.begin('secrets: no tokens, private keys or password hashes')
    rxs = [(re.compile(rx, re.M), what) for rx, what in SECRETS]
    for p, text in sorted(texts.items()):
        for rx, what in rxs:
            for m in rx.finditer(text):
                rep.bad('%s:%d: %s' % (p, text.count('\n', 0, m.start()) + 1, what))
    rep.begin('addresses: no private network address' + (' in lines added since %s' % base[:12] if base else ''))
    added = added_lines(repo, base) if base else None
    if base and added is None:
        rep.bad('git diff %s HEAD failed: is the base commit fetched?' % base)
        return
    old = 0
    for p, text in sorted(texts.items()):
        for n, line in enumerate(text.split('\n'), 1):
            for m in ADDRESS.finditer(line):
                if added is not None and n in added.get(p, ()):
                    rep.bad('%s:%d: %s (write <printer-ip> or 192.0.2.x)' % (p, n, m.group(0)))
                elif added is None:
                    rep.note('%s:%d: %s' % (p, n, m.group(0)))
                else:
                    old += 1
    if old:
        rep.note('%d in lines that were there before' % old)


def shebang(text):
    m = re.match(r'#!\s*(\S+)(?:\s+(\S+))?', text)
    if not m:
        return ''
    prog = os.path.basename(m.group(1))
    return os.path.basename(m.group(2) or '') if prog == 'env' else prog


def klipper_config(rep, p, text, jinja):
    """Klipper reads a config file with configparser after cutting comments (klippy/configfile.py)"""
    lines = [line.split('#', 1)[0] for line in text.split('\n')]
    cfg = configparser.RawConfigParser(strict=False, inline_comment_prefixes=(';', '#'))
    try:
        cfg.read_string('\n'.join(lines), p)
    except configparser.Error as e:
        rep.bad('%s: %s' % (p, ' '.join(str(e).split())))
        return
    if jinja is None:
        return
    for section in cfg.sections():
        if section.split()[0] in ('gcode_macro', 'delayed_gcode') and cfg.has_option(section, 'gcode'):
            try:
                jinja.parse(cfg.get(section, 'gcode'))
            except Exception as e:  # noqa: BLE001 - jinja2's own errors
                rep.bad('%s: [%s] gcode: line %s of the macro: %s' % (p, section, getattr(e, 'lineno', '?'), e))


def check_syntax(rep, repo, texts):
    rep.begin('syntax: shell, Python, JSON, YAML, TOML, Klipper config, patches')
    try:
        import yaml
    except ImportError:
        yaml = None
        rep.tool('YAML files (no python3-yaml)')
    try:
        import jinja2
        jinja = jinja2.Environment('{%', '%}', '{', '}', extensions=['jinja2.ext.do', 'jinja2.ext.loopcontrols'])
    except ImportError:
        jinja = None
        rep.tool('macros in Klipper config files (no python3-jinja2)')
    shellcheck = shutil.which('shellcheck')
    if not shellcheck:
        rep.tool('shell scripts (no shellcheck)')
    shells, n = {}, {}
    for p, text in sorted(texts.items()):
        low, bang = p.lower(), shebang(text)
        if low.endswith('.py') or bang.startswith('python'):
            n['Python'] = n.get('Python', 0) + 1
            try:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore')
                    compile(text, p, 'exec', dont_inherit=True)
            except (SyntaxError, ValueError) as e:
                rep.bad('%s:%s: %s' % (p, getattr(e, 'lineno', '?'), getattr(e, 'msg', e)))
        elif bang in ('sh', 'bash', 'dash', 'ash') or (low.endswith('.sh') and not bang):
            n['shell'] = n.get('shell', 0) + 1
            shells.setdefault('bash' if bang == 'bash' else 'sh', []).append(p)
        elif low.endswith('.json'):
            n['JSON'] = n.get('JSON', 0) + 1
            try:
                json.loads(text)
            except ValueError as e:
                rep.bad('%s: %s' % (p, e))
        elif low.endswith(('.yml', '.yaml')) and yaml:
            n['YAML'] = n.get('YAML', 0) + 1
            try:
                list(yaml.safe_load_all(text))
            except yaml.YAMLError as e:
                rep.bad('%s: %s' % (p, ' '.join(str(e).split())))
        elif low.endswith('.toml'):
            n['TOML'] = n.get('TOML', 0) + 1
            try:
                tomllib.loads(text)
            except tomllib.TOMLDecodeError as e:
                rep.bad('%s: %s' % (p, e))
        elif low.endswith('.cfg') and (p.startswith(FOLDER + 'klipper/') or KLIPPER_SECTION.search(text)):
            n['Klipper config'] = n.get('Klipper config', 0) + 1
            klipper_config(rep, p, text, jinja)
        elif low.endswith('.patch') and re.match(r'meta-[^/]+/', p):
            n['layer patches'] = n.get('layer patches', 0) + 1
            if not re.search(r'^Upstream-Status: ', text, re.M):
                rep.bad('%s: no Upstream-Status line' % p)
    for dialect, paths in shells.items():
        for i in range(0, len(paths) if shellcheck else 0, 50):
            r = subprocess.run([shellcheck, '-S', 'error', '-s', dialect, '-f', 'gcc', '--', *paths[i:i + 50]],
                               cwd=repo, capture_output=True, text=True, check=False)
            for line in r.stdout.splitlines():
                rep.bad(line)
            if r.returncode not in (0, 1):
                rep.bad('shellcheck: ' + r.stderr.strip())
    print('  read: ' + (', '.join('%d %s' % (v, k) for k, v in n.items()) or 'nothing'))
    rep.count += 1


def check_layers(rep, name, repo, repos):
    rep.begin('layers: check/layer-scope.py --strict')
    if not repos:
        rep.tool('layer-scope (no --repos)')
        return
    here = os.path.dirname(os.path.abspath(__file__))
    with tempfile.TemporaryDirectory() as tmp:
        for d in sorted(os.listdir(repos)):	# this repository from --repo, the others as they are
            src = os.path.abspath(repo) if d == name else os.path.join(os.path.abspath(repos), d)
            if glob.glob(os.path.join(src, 'meta-*', 'conf', 'layer.conf')):
                os.symlink(src, os.path.join(tmp, d))
        if not os.path.lexists(os.path.join(tmp, name)):
            os.symlink(os.path.abspath(repo), os.path.join(tmp, name))
        r = subprocess.run([sys.executable, os.path.join(here, 'layer-scope.py'), '--strict', '--repos', tmp],
                           capture_output=True, text=True, check=False)
    for line in (r.stdout + r.stderr).rstrip().splitlines():
        print('  ' + line.replace(tmp + os.sep, '').replace(tmp.lstrip(os.sep) + os.sep, ''))
    rep.count += 1
    if r.returncode:
        rep.findings += 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument('--name', required=True)
    ap.add_argument('--repo', default='.')
    ap.add_argument('--kiln-os', required=True)
    ap.add_argument('--repos')
    ap.add_argument('--base')
    ap.add_argument('--strict', action='store_true')
    a = ap.parse_args()
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]*', a.name):
        ap.error('--name: a repository name')
    for d in (a.repo, a.kiln_os, a.repos):
        if d and not os.path.isdir(d):
            ap.error('no folder ' + d)
    rep = Report()
    print('printer-repo: %s' % a.name)
    files = files_of(a.repo)
    check_files(rep, a.name, a.repo, files, a.kiln_os)
    check_dates(rep, a.repo, files, a.kiln_os)
    texts = check_binaries(rep, a.repo, files)
    check_secrets(rep, a.repo, texts, a.base)
    check_syntax(rep, a.repo, texts)
    check_layers(rep, a.name, a.repo, a.repos)
    rep.end()
    print('\nprinter-repo: %s: %d files, findings: %d%s' % (
        a.name, len(files), rep.findings,
        ', not checked: ' + '; '.join(rep.missing) if rep.missing else ''))
    return 1 if a.strict and (rep.findings or rep.missing) else 0


if __name__ == '__main__':
    sys.exit(main())
