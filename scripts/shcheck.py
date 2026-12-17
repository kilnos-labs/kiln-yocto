#!/usr/bin/env python3
# Shell-parse pre-check: runs every shell function in the layers' recipes,
# classes and includes through bitbake's own ShellParser (pysh), the parser
# that halts a whole build at parse time (e.g. AD5X round 7: pysh has no
# $(( )) arithmetic). Run before each build round; seconds, no Tower round.
#   scripts/shcheck.py [-v] [FILE|DIR ...]     (default: the meta-* layers)
# Env: BITBAKE_LIB, bitbake's lib folder at the kas pin (default
# /scratch/work/bitbake/lib, the kas container's checkout).
# Exit 1 when a function does not parse. From the kernel helper's check.
import logging, os, re, sys

sys.path.insert(0, os.environ.get('BITBAKE_LIB', '/scratch/work/bitbake/lib'))
import bb.codeparser  # noqa: E402

FUNC = re.compile(r'^([A-Za-z0-9_:${}.-]+)\(\) \{\n(.*?)^\}', re.S | re.M)
EXT = ('.bb', '.bbappend', '.bbclass', '.inc')

verbose = '-v' in sys.argv
args = [a for a in sys.argv[1:] if a != '-v']
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if not args:
    args = [os.path.join(root, d) for d in sorted(os.listdir(root)) if d.startswith('meta-')]

files = []
for a in args:
    if os.path.isdir(a):
        for dp, _, fs in os.walk(a):
            files += [os.path.join(dp, f) for f in fs if f.endswith(EXT)]
    else:
        files.append(a)

log = logging.getLogger('shcheck')
bad = n = 0
for path in sorted(files):
    src = open(path, encoding='utf-8').read()
    # FUNC is anchored at the line start, so "python foo() {" (Python bodies)
    # never matches
    for m in FUNC.finditer(src):
        n += 1
        name = m.group(1)
        try:
            bb.codeparser.ShellParser(name, log).parse_shell(m.group(2))
            if verbose:
                print(f'{os.path.relpath(path, root)} {name} ok')
        except Exception as e:
            bad += 1
            line = src.count('\n', 0, m.start()) + 1
            print(f'{os.path.relpath(path, root)}:{line} {name} FAIL {e!r}'[:400])
print(f'shcheck: {n} shell functions in {len(files)} files, {bad} do not parse')
sys.exit(1 if bad else 0)
