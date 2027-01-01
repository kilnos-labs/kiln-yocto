#!/usr/bin/env python3
"""Report machine and SoC overrides used at the wrong layer level.

Prints findings and exits 0; --strict, as the pull request check runs it:
exit 1 when there are findings. Reads the layer files only; no bitbake, no build, no network.

  check/layer-scope.py                 every meta-* layer of this repository
  check/layer-scope.py --repos DIR     and of the printers' repositories checked
                                       out in DIR (kas checkout of kas/printers.yml)
  check/layer-scope.py meta-kiln ../meta-creator5/meta-creator5
  check/layer-scope.py --machine creator5=meta-creator5 ...

Levels (docs/printer-interface.md, "Levels"):
  core     meta-kiln: no machine, SoC or family names in overrides
  soc      a layer whose machine include adds a MACHINEOVERRIDES name
           (meta-kiln-x2600: x2600, meta-kiln-rk3328: rk3328): its own
           override only
  family   meta-flashforge-x2600 and the like (MACHINEOVERRIDES from a
           layer that isn't meta-kiln-*): its own override and its SoC's
  printer  the layer whose collection is named after a machine (meta-ad5x:
           ad5x): that machine's override only

What it looks at, in .bb, .bbappend, .bbclass, .inc and .conf files:
  - override components on the left of an assignment or function
    (FOO:ad5x = ..., do_install:append:creator5(), PACKAGES:prepend:x2600)
  - COMPATIBLE_MACHINE values
  - Python comparisons with a machine name (d.getVar('X') == 'creator5')
  - machine confs (conf/machine/<machine>.conf) outside the printer's layer
  - a printer layer's bbappend of a recipe that isn't MACHINE_ARCH (a tune's,
    allarch or native one, so also every upstream recipe): it would have
    another signature for that printer. The recipe is looked up in the given
    layers, so give a printer layer together with the layers it depends on
  - LAYERDEPENDS: a layer written for another version of meta-kiln or of
    another given layer ("kiln (=1)" and LAYERVERSION_kiln), which BitBake
    would refuse. A layer that names no version of kiln is listed, not a finding
"""
import argparse
import glob
import os
import re
import sys

EXTS = ('.bb', '.bbappend', '.bbclass', '.inc', '.conf')
# The left side of an assignment, a variable flag or a function definition
LHS = re.compile(
    r'^\s*(?:export\s+)?(?:(?:python|fakeroot)\s+)*'
    r'(?P<name>[A-Za-z0-9_${}@\-./+~]+(?::[A-Za-z0-9_${}\-+~]+)*)'
    r'\s*(?:\(\s*\)|\[[^\]]*\])?\s*(?:\?\?=|\?=|:=|\+=|=\+|\.=|=\.|=|\{)')
COMPAT = re.compile(r'^\s*COMPATIBLE_MACHINE(?::[A-Za-z0-9_${}\-]+)*\s*[?:+.]*=\s*"([^"]*)"')
# What makes a recipe the machine's own: MACHINE_ARCH, or a class that sets it
MACHARCH = re.compile(r'^\s*PACKAGE_ARCH(?::[A-Za-z0-9_${}\-]+)*\s*[?:]*=\s*"\$\{MACHINE_ARCH\}"'
                      r'|^\s*inherit\s(?:.*\s)?(?:kernel|image|kiln-image)(?:\s|$)')
MOVR = re.compile(r'MACHINEOVERRIDES\s*=\.\s*"([^"]*)"')


def logical_lines(path):
    """(first line number, text) with backslash continuations joined."""
    with open(path, encoding='utf-8', errors='replace') as f:
        buf, start = '', None
        for n, line in enumerate(f, 1):
            line = line.rstrip('\n')
            if start is None:
                start = n
            if line.endswith('\\'):
                buf += line[:-1] + ' '
                continue
            yield start, buf + line
            buf, start = '', None
        if buf:
            yield start, buf


def layer_files(layer):
    for root, dirs, files in os.walk(layer):
        dirs[:] = sorted(d for d in dirs if not d.startswith('.'))
        for f in sorted(files):
            if f.endswith(EXTS):
                yield os.path.join(root, f)


def collection(layer):
    p = os.path.join(layer, 'conf', 'layer.conf')
    if os.path.isfile(p):
        for _, t in logical_lines(p):
            m = re.match(r'\s*BBFILE_COLLECTIONS\s*\+?=\s*"\s*([^"\s]+)', t)
            if m:
                return m.group(1)
    return os.path.basename(os.path.normpath(layer))


def machine_arch(path):
    return any(MACHARCH.match(t) for _, t in logical_lines(path))


def recipe_name(path):
    """The recipe a .bb or .bbappend file is for: its name up to the '_'."""
    return os.path.splitext(os.path.basename(path))[0].split('_')[0]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('layers', nargs='*', help='layer folders (default: ./meta-*)')
    ap.add_argument('--repos', metavar='DIR', help='also every meta-* layer of the repositories in DIR')
    ap.add_argument('--machine', action='append', default=[], metavar='MACHINE=LAYER',
                    help='a machine whose conf is not in the given layers, and its printer layer folder name')
    ap.add_argument('--strict', action='store_true', help='exit 1 when there are findings')
    a = ap.parse_args()

    top = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    layers = a.layers or sorted(os.path.join(top, d) for d in os.listdir(top)
                                if d.startswith('meta-') and os.path.isdir(os.path.join(top, d)))
    if a.repos:
        found = sorted(glob.glob(os.path.join(a.repos, '*', 'meta-*', 'conf', 'layer.conf')))
        if not found:
            ap.error('no layers in ' + a.repos)
        layers += [os.path.dirname(os.path.dirname(p)) for p in found]
    layers = [os.path.abspath(l) for l in layers]
    twice = {os.path.basename(l) for l in layers if [os.path.basename(x) for x in layers].count(os.path.basename(l)) > 1}
    if twice:
        ap.error('in two places: ' + ' '.join(sorted(twice)))
    rel = lambda p: os.path.relpath(p, os.path.commonpath(layers + [top]) if len(layers) > 1 else os.path.dirname(layers[0]))
    lname = {l: os.path.basename(l) for l in layers}
    coll = {l: collection(l) for l in layers}

    # Machines (conf/machine/*.conf) and the override names machine includes add
    machines = {}		# machine -> layer of its conf
    socovr = {}		# SoC/family override -> layer that adds it
    for l in layers:
        md = os.path.join(l, 'conf', 'machine')
        if os.path.isdir(md):
            for f in sorted(os.listdir(md)):
                if f.endswith('.conf'):
                    machines[f[:-5]] = l
        for p in layer_files(os.path.join(l, 'conf')) if os.path.isdir(os.path.join(l, 'conf')) else ():
            for _, t in logical_lines(p):
                m = MOVR.search(t)
                if m:
                    for o in re.sub(r'\$\{@[^}]*\}', '', m.group(1)).split(':'):
                        if re.fullmatch(r'[A-Za-z0-9_-]+', o) and o not in machines:
                            socovr.setdefault(o, l)
    for spec in a.machine:
        m, _, ln = spec.partition('=')
        machines.setdefault(m, None)
    socovr = {o: l for o, l in socovr.items() if o not in machines}

    # Levels
    level = {}
    for l in layers:
        n = lname[l]
        if n == 'meta-kiln':
            level[l] = 'core'
        elif coll[l] in machines or n[5:] in machines:
            level[l] = 'printer'
        elif l in socovr.values():
            level[l] = 'soc' if n.startswith('meta-kiln-') else 'family'
        else:
            level[l] = 'other'
    own = {l: {coll[l], lname[l][5:]} for l in layers}
    printer_layer = {}	# machine -> layer folder name of its printer layer
    for m in machines:
        for l in layers:
            if level[l] == 'printer' and m in own[l]:
                printer_layer[m] = lname[l]
    for spec in a.machine:
        m, _, ln = spec.partition('=')
        if ln:
            printer_layer[m] = os.path.basename(os.path.normpath(ln))

    findings = []

    def add(kind, path, n, msg):
        findings.append((kind, rel(path), n, msg))

    # The interface version each layer is written for
    version, needs, unversioned = {}, {}, []
    for l in layers:
        p = os.path.join(l, 'conf', 'layer.conf')
        for n, t in logical_lines(p) if os.path.isfile(p) else ():
            m = re.match(r'\s*LAYER(VERSION|DEPENDS)_(\S+)\s*\+?=\s*"([^"]*)"', t)
            if m and m.group(1) == 'VERSION':
                version[m.group(2)] = m.group(3).strip()
            elif m:
                needs[l] = (p, n, dict(re.findall(r'([\w.-]+)(?:\s*\(=\s*([^)\s]+)\s*\))?', m.group(3))))
    for l in layers:
        p, n, deps = needs.get(l, ('', 0, {}))
        for dep, want in deps.items():
            if want and dep in version and version[dep] != want:
                add('layer-version', p, n, '%s is written for %s version %s, and this is version %s' % (lname[l], dep, want, version[dep]))
        if level[l] != 'core' and not deps.get('kiln'):
            unversioned.append(lname[l])

    mach_re = '|'.join(re.escape(m) for m in sorted(machines, key=len, reverse=True)) or r'(?!x)x'
    cmp_re = re.compile(r"""(?:[=!]=\s*['"](%s)['"])|(?:['"](%s)['"]\s*[=!]=)""" % (mach_re, mach_re))

    recipes = {}	# recipe name -> its .bb files in the given layers
    for l in layers:
        for p in layer_files(l):
            if p.endswith('.bb'):
                recipes.setdefault(recipe_name(p), []).append(p)

    for l in layers:
        lv = level[l]
        mine = own[l]
        if lv == 'printer':
            for p in layer_files(l):
                if not p.endswith('.bbappend') or machine_arch(p):
                    continue
                bbs = recipes.get(recipe_name(p))
                if bbs and all(machine_arch(b) for b in bbs):
                    continue
                n = next((n for n, t in logical_lines(p) if t.strip() and not t.lstrip().startswith('#')), 1)
                add('shared-in-printer', p, n, '%s is %s: a bbappend in %s gives it another signature for that printer; '
                    'the SoC layer sets it once for the tune, or a MACHINE_ARCH recipe in %s does the printer\'s part'
                    % (recipe_name(p), 'not MACHINE_ARCH' if bbs else 'not a recipe of the given layers', lname[l], lname[l]))
        # Machine confs outside their printer layer
        md = os.path.join(l, 'conf', 'machine')
        if lv != 'printer' and os.path.isdir(md):
            for f in sorted(os.listdir(md)):
                m = f[:-5]
                if f.endswith('.conf') and m in printer_layer:
                    add('machine-conf', os.path.join(md, f), 1,
                        '%s.conf is in %s (%s level), not in its printer layer %s' % (m, lname[l], lv, printer_layer[m]))
        for p in layer_files(l):
            for n, t in logical_lines(p):
                s = t.lstrip()
                if not s or s.startswith('#'):
                    continue
                hits = []
                m = LHS.match(t)
                if m:
                    comps = m.group('name').split(':')[1:]
                    for c in comps:
                        if c in machines or c in socovr:
                            hits.append((c, 'override :%s on %s' % (c, m.group('name'))))
                m = COMPAT.match(t)
                if m:
                    for w in re.findall(r'[A-Za-z0-9_\-]+', m.group(1)):
                        if w in machines or w in socovr:
                            hits.append((w, 'COMPATIBLE_MACHINE names %s' % w))
                if not s.startswith(('COMPATIBLE_MACHINE', 'KILN_PRINTER ')):
                    for mm in cmp_re.finditer(t):
                        w = mm.group(1) or mm.group(2)
                        hits.append((w, 'compares a value with the machine name %r' % w))
                for name, what in hits:
                    if name in machines:
                        if lv == 'printer' and name in mine:
                            continue
                        if lv == 'printer':
                            add('other-printer', p, n, "%s: %s's name in %s's layer (printer layers use only their own machine)" % (what, name, lname[l]))
                        elif printer_layer.get(name):
                            add('machine-outside-printer', p, n, '%s in %s (%s level): belongs in %s' % (what, lname[l], lv, printer_layer[name]))
                        else:
                            add('machine-outside-printer', p, n, '%s in %s (%s level): a machine with no printer layer here' % (what, lname[l], lv))
                    else:
                        owner = socovr[name]
                        if owner == l:
                            continue
                        if lv == 'core':
                            add('soc-in-core', p, n, '%s in meta-kiln: core uses no SoC or family override' % what)
                        elif lv == 'printer':
                            add('soc-in-printer', p, n, '%s in %s: applies to every %s printer; belongs in %s (or its family layer)' % (what, lname[l], name, lname[owner]))
                        elif lv == 'family' and level.get(owner) == 'soc':
                            continue
                        else:
                            add('soc-elsewhere', p, n, '%s in %s (%s level); %s is %s\'s' % (what, lname[l], lv, name, lname[owner]))

    kinds = {
        'layer-version': 'layers for another version of the interface',
        'machine-conf': 'machine confs outside their printer layer',
        'machine-outside-printer': 'machine names in core, SoC or family layers',
        'other-printer': "another printer's machine name in a printer layer",
        'soc-in-core': 'SoC or family overrides in core',
        'soc-in-printer': 'SoC or family overrides in a printer layer (shared with the other printers of the SoC)',
        'shared-in-printer': "a printer layer's bbappend of a recipe other machines share",
        'soc-elsewhere': "a SoC or family override in another SoC's or family's layer",
    }
    print('layer-scope (docs/printer-interface.md, "Override names by level")')
    print('layers: ' + ', '.join('%s=%s' % (lname[l], level[l]) for l in layers))
    print('machines: ' + ', '.join('%s (%s)' % (m, printer_layer.get(m, 'no printer layer')) for m in sorted(machines)))
    print('SoC/family overrides: ' + (', '.join('%s (%s)' % (o, lname[l]) for o, l in sorted(socovr.items())) or 'none'))
    if unversioned:
        print('no version of meta-kiln in LAYERDEPENDS: ' + ', '.join(unversioned))
    for k, title in kinds.items():
        fs = [f for f in findings if f[0] == k]
        if not fs:
            continue
        print('\n%s: %d' % (title, len(fs)))
        for _, p, n, msg in fs:
            print('  %s:%d: %s' % (p, n, msg))
    print('\nfindings: %d (%s)' % (len(findings), ', '.join('%s %d' % (k, sum(1 for f in findings if f[0] == k)) for k in kinds if any(f[0] == k for f in findings)) or 'none'))
    return 1 if a.strict and findings else 0


if __name__ == '__main__':
    sys.exit(main())
