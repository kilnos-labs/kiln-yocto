#!/usr/bin/env python3
"""The commits a build takes its repositories from.

  scripts/pins.py KAS...              every repository: NAME URL BRANCH COMMIT
  scripts/pins.py --printers KAS...   only the printers' (kas/printers.yml)
  scripts/pins.py --overrides KAS...  every repository but kiln-os as the
                                      "overrides:" part of a release's kas file

KAS is a kas command line's file list (kas/ad5x.yml:kas/release-v1.3.1.yml),
read as kas does it: includes first, then later files over earlier ones, then
the overrides. Several KAS: the repositories of all; one with two different
commits is an error. Only local includes (this repository has no others).
"""
import os
import re
import sys

import yaml

TOP = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))


def merge(a, b):
    out = dict(a)
    for k, v in b.items():
        out[k] = merge(out[k], v) if isinstance(out.get(k), dict) and isinstance(v, dict) else v
    return out


def load(path):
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


def main(argv):
    opt = argv.pop(0) if argv and argv[0].startswith('--') else ''
    if opt not in ('', '--printers', '--overrides') or not argv:
        sys.exit(__doc__)
    found = {}
    for chain in argv:
        for name, pin in pins(chain).items():
            if found.setdefault(name, pin) != pin:
                sys.exit('pins: two commits of %s' % name)
    if opt == '--printers':
        own = pins('kas/printers.yml')
        found = {n: p for n, p in found.items() if n in own}
    if opt == '--overrides':
        print('overrides:\n  repos:')
        for name, (_, branch, commit) in sorted(found.items()):
            if name != 'kiln-os':
                print('    %s:\n      branch: "%s"\n      commit: %s' % (name, branch, commit))
        return
    for name, pin in sorted(found.items()):
        print(name, *pin)


if __name__ == '__main__':
    main(sys.argv[1:])
