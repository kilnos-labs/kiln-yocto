#!/usr/bin/env python3
"""The commits a build takes its repositories from.

  scripts/pins.py KAS...              every repository: NAME URL BRANCH COMMIT
  scripts/pins.py --printers KAS...   only the printers' (kas/printers.yml)
  scripts/pins.py --overrides KAS...  every repository but kiln-os as the
                                      "overrides:" part of a release's kas file
  scripts/pins.py --overrides-from MANIFEST KAS...   the same, with the
                                      commits of MANIFEST in it
  scripts/pins.py --check MANIFEST KAS...
  scripts/pins.py --write MANIFEST

KAS is a kas command line's file list (kas/ad5x.yml:kas/release-v1.3.1.yml),
read as kas does it: includes first, then later files over earlier ones, then
the overrides. Several KAS: the repositories of all; one with two different
commits is an error. Only local includes (this repository has no others).

MANIFEST is tools/printer-repos.toml of the kiln-os commit a build uses ("-":
stdin), the one place the printers' commits are decided. An empty one, or one
whose repositories have no commit yet, asks for nothing.
  --write  puts its commits into kas/printers.yml
  --check  prints the names it pins; exit 1 when KAS has another commit or
           address for one of them
"""
import os
import re
import sys
import tomllib

TOP = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
PRINTERS = 'kas/printers.yml'


def merge(a, b):
    out = dict(a)
    for k, v in b.items():
        out[k] = merge(out[k], v) if isinstance(out.get(k), dict) and isinstance(v, dict) else v
    return out


def load(path):
    import yaml
    with open(os.path.join(TOP, path), encoding='utf-8') as f:	# an absolute path stays one
        cfg = yaml.safe_load(f)
    out = {}
    for inc in cfg.get('header', {}).get('includes', []):
        if not isinstance(inc, str):
            sys.exit('pins: %s includes a file of another repository' % path)
        out = merge(out, load(inc))
    return merge(out, cfg)


def pins(chain):
    cfg = {}
    for f in chain.split(':'):
        cfg = merge(cfg, load(f))
    over = (cfg.get('overrides') or {}).get('repos') or {}
    out = {}
    for name, r in (cfg.get('repos') or {}).items():
        r = merge(r or {}, over.get(name) or {})
        if r.get('url') is None:	# this repository
            continue
        if not re.fullmatch('[0-9a-f]{40}', str(r.get('commit'))) or not r.get('branch'):
            sys.exit('pins: %s: %s needs a branch and a 40-digit commit' % (chain, name))
        out[name] = (r['url'], r['branch'], r['commit'])
    return out


def all_pins(chains):
    found = {}
    for chain in chains:
        for name, pin in pins(chain).items():
            if found.setdefault(name, pin) != pin:
                sys.exit('pins: two commits of %s' % name)
    return found


def manifest(path):
    """{name: (url, commit)} of the repositories kiln-os pins"""
    if path == '-':
        text = sys.stdin.read()
    else:
        with open(path, encoding='utf-8') as f:
            text = f.read()
    try:
        repos = tomllib.loads(text).get('repos', {})
    except tomllib.TOMLDecodeError as e:
        sys.exit("pins: kiln-os's printer-repos.toml: %s" % e)
    out = {}
    for name, r in repos.items():
        if 'commit' not in r:	# its files are still in kiln-os
            continue
        if not re.fullmatch('[0-9a-f]{40}', str(r['commit'])):
            sys.exit("pins: kiln-os's printer-repos.toml: %s: %r is not a 40-digit commit" % (name, r['commit']))
        out[name] = (r.get('url', ''), r['commit'])
    return out


def check(want, chains):
    have = all_pins(chains)
    bad = []
    for name, (url, commit) in want.items():
        if name not in have:
            bad.append('%s: kiln-os pins it, the kas files have no such repository' % name)
            continue
        if have[name][2] != commit:
            bad.append('%s: kiln-os pins %s, the kas files %s' % (name, commit[:12], have[name][2][:12]))
        if have[name][0].removesuffix('.git') != url.removesuffix('.git'):
            bad.append('%s: kiln-os has %s, the kas files %s' % (name, url, have[name][0]))
    if bad:
        sys.exit("pins: not as kiln-os's tools/printer-repos.toml (scripts/pins.py --write puts its commits into %s):\n  %s"
                 % (PRINTERS, '\n  '.join(bad)))
    for name in want:
        print(name)


def write(want):
    path = os.path.join(TOP, PRINTERS)
    with open(path, encoding='utf-8') as f:
        text = f.read()
    for name, (_, commit) in want.items():
        # the repository's block: up to the next line that isn't further in
        text, n = re.subn(r'(?m)(^  %s:\n(?:    .*\n)*?    commit: ).*$' % re.escape(name), r'\g<1>' + commit, text)
        if n != 1:
            sys.exit('pins: no commit line of %s in %s: nothing written' % (name, PRINTERS))
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
    check(want, [PRINTERS])


def main(argv):
    opt = argv.pop(0) if argv and argv[0].startswith('--') else ''
    if opt not in ('', '--printers', '--overrides', '--overrides-from', '--check', '--write') or not argv:
        sys.exit(__doc__)
    if opt in ('--check', '--write'):
        want = manifest(argv.pop(0))
        if bool(argv) != (opt == '--check'):
            sys.exit(__doc__)
        return check(want, argv) if argv else write(want)
    want = manifest(argv.pop(0)) if opt == '--overrides-from' else {}
    if not argv:
        sys.exit(__doc__)
    found = all_pins(argv)
    for name, (url, commit) in want.items():
        if name not in found or found[name][0].removesuffix('.git') != url.removesuffix('.git'):
            sys.exit('pins: kiln-os pins %s (%s), %s has %s'
                     % (name, url, PRINTERS, found[name][0] if name in found else 'no such repository'))
        found[name] = (*found[name][:2], commit)
    if opt == '--printers':
        own = pins(PRINTERS)
        found = {n: p for n, p in found.items() if n in own}
    if opt.startswith('--overrides'):
        print('overrides:\n  repos:')
        for name, (_, branch, commit) in sorted(found.items()):
            if name != 'kiln-os':
                print('    %s:\n      branch: "%s"\n      commit: %s' % (name, branch, commit))
        return
    for name, pin in sorted(found.items()):
        print(name, *pin)


if __name__ == '__main__':
    main(sys.argv[1:])
