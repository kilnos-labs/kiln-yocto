#!/bin/bash
# Same-tune report: do tasks of recipes that machines share (the tune's
# package arch, allarch, native) have the same signature on every machine?
# The idea of oe-selftest's test_sstate_sametune_samesigs and
# test_sstate_allarch_samesigs. Report only: prints findings, exits 0 (a
# usage error exits 2). docs/printer-interface.md, "Checks".
#
#   check/sametune.sh dump OUT.sigs TARGET...
#       In a build environment (kas shell): bitbake -S none -S lockedsigs
#       TARGET..., then the task list of that run (sigdata written by it, in
#       TMPDIR and in the multiconfigs' TMPDIRs next to it) into OUT.sigs,
#       and bitbake's locked-sigs.inc next to it (OUT.locked-sigs.inc).
#       No task runs, nothing is fetched or built.
#   check/sametune.sh list OUT.sigs [LABEL=]DIR...
#       From sigdata that already exist (an earlier build or dump): DIR is a
#       TMPDIR or its stamps folder; the newest sigdata per task is taken,
#       so use a TMPDIR that holds one machine's runs only. LABEL (default
#       "main" for the first DIR, the folder name for the others) must be the
#       same across machines for the same kind of build (main, recovery).
#   check/sametune.sh compare A.sigs B.sigs...
#       The report. A file's name (without .sigs) is its machine.
#
# Sig list lines: LABEL ARCH PN TASK HASH SIGDATA-PATH. The hash is the one
# in the sigdata file name: the task hash with BB_SIGNATURE_HANDLER
# OEBasicHash and no hash server (compare those), the unified hash with a
# hash server, which can hide a difference.
set -euo pipefail

usage() { sed -n '2,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 2; }

# Sigdata files under the stamps folders given (LABEL=STAMPS), newest per
# task, as sig list lines on stdout. $1: find options (-newer MARK) or ""
list_stamps() {
	local newer=$1; shift
	local a label dir
	for a in "$@"; do
		label=${a%%=*}; dir=${a#*=}
		# shellcheck disable=SC2086
		find "$dir" -mindepth 3 -maxdepth 3 -type f -name '*.sigdata.*' $newer -printf "$label\t%T@\t%P\t$dir\n" 2>/dev/null
	done | python3 -c '
import re, sys
best = {}
for line in sys.stdin:
    label, t, rel, d = line.rstrip("\n").split("\t")
    arch, pn, f = rel.split("/", 2)
    m = re.match(r"^.*\.(do_[A-Za-z0-9_]+?)(_setscene)?\.sigdata\.([0-9a-f]+)$", f)
    if not m or m.group(2):
        continue
    k = (label, arch, pn, m.group(1))
    if k not in best or float(t) > best[k][0]:
        best[k] = (float(t), m.group(3), d + "/" + rel)
for k in sorted(best):
    print(" ".join(k + best[k][1:]))
'
}

stamps_of() {	# DIR: a TMPDIR or a stamps folder
	if [ -d "$1/stamps" ]; then echo "$1/stamps"; else echo "$1"; fi
}

cmd=${1:-}; [ $# -gt 0 ] && shift || true
case $cmd in
dump)
	[ $# -ge 2 ] || usage
	out=$(realpath -m "$1"); shift
	command -v bitbake >/dev/null || { echo "sametune: no bitbake here (run it in a kas shell)" >&2; exit 2; }
	tmpdir=$(bitbake-getvar -q --value TMPDIR | tail -1)
	machine=$(bitbake-getvar -q --value MACHINE | tail -1)
	[ -d "$tmpdir" ] || mkdir -p "$tmpdir"
	mark=$(mktemp "$tmpdir/.sametune.XXXXXX")
	rm -f locked-sigs.inc
	echo "sametune: bitbake -S none -S lockedsigs $* (MACHINE $machine, TMPDIR $tmpdir)"
	rc=0; bitbake -S none -S lockedsigs "$@" || rc=$?
	[ ! -f locked-sigs.inc ] || mv locked-sigs.inc "${out%.sigs}.locked-sigs.inc"
	# The main TMPDIR is "main"; a multiconfig's TMPDIR next to it is named
	# by its folder without the machine name (kiln-ad5x-recovery and
	# kiln-creator5-recovery: kiln-recovery), so machines line up
	args=("main=$tmpdir/stamps")
	for s in "$(dirname "$tmpdir")"/*/stamps; do
		[ -d "$s" ] && [ "$s" != "$tmpdir/stamps" ] || continue
		l=$(basename "$(dirname "$s")"); l=${l//-$machine-/-}; l=${l//-$machine/}
		args+=("$l=$s")
	done
	list_stamps "-newer $mark" "${args[@]}" > "$out"
	rm -f "$mark"
	echo "sametune: $(wc -l < "$out") task signatures in $out (bitbake rc=$rc)"
	exit 0
	;;
list)
	[ $# -ge 2 ] || usage
	out=$1; shift
	args=() first=1
	for a in "$@"; do
		if [[ $a == *=* ]]; then l=${a%%=*}; d=${a#*=}
		elif [ -n "$first" ]; then l=main; d=$a
		else l=$(basename "$a"); d=$a; fi
		first=
		args+=("$l=$(stamps_of "$d")")
	done
	list_stamps "" "${args[@]}" > "$out"
	echo "sametune: $(wc -l < "$out") task signatures in $out"
	exit 0
	;;
compare)
	[ $# -ge 2 ] || usage
	exec python3 - "$@" <<'EOF'
import collections, os, sys
order = ['do_fetch', 'do_unpack', 'do_patch', 'do_preconfigure', 'do_prepare_recipe_sysroot',
         'do_configure', 'do_compile', 'do_install', 'do_populate_sysroot', 'do_package',
         'do_packagedata', 'do_package_write_ipk', 'do_package_qa', 'do_build']
rank = lambda t: (order.index(t) if t in order else len(order), t)
sigs = {}		# (label, arch, pn, task) -> {machine: (hash, path)}
count = collections.Counter()
for f in sys.argv[1:]:
    m = os.path.basename(f)
    m = m[:-5] if m.endswith('.sigs') else m
    with open(f) as fh:
        for line in fh:
            p = line.split()
            if len(p) < 5 or p[0].startswith('#'):
                continue
            sigs.setdefault(tuple(p[:4]), {})[m] = (p[4], p[5] if len(p) > 5 else '')
            count[m] += 1
machines = sorted(count)
print('sametune: report only (docs/printer-interface.md, "Same tune")')
print('machines: ' + ', '.join('%s (%d tasks)' % (m, count[m]) for m in machines))
byarch = collections.defaultdict(dict)
for k, v in sigs.items():
    if len(v) > 1:
        byarch[k[1]][k] = v
total = 0
for arch in sorted(byarch):
    tasks = byarch[arch]
    ms = sorted({m for v in tasks.values() for m in v})
    diff = {k: v for k, v in tasks.items() if len({h for h, _ in v.values()}) > 1}
    recipes = collections.defaultdict(list)
    for k in diff:
        recipes[(k[0], k[2])].append(k[3])
    total += len(diff)
    print('\n%s: %s: %d shared tasks, %d differ, in %d recipes' % (arch, ' '.join(ms), len(tasks), len(diff), len(recipes)))
    for (label, pn), ts in sorted(recipes.items()):
        ts.sort(key=rank)
        v = diff[(label, arch, pn, ts[0])]
        print('  %s %s: %d tasks differ, first %s: %s' % (label, pn, len(ts), ts[0],
              ' '.join('%s=%s' % (m, v[m][0][:12]) for m in sorted(v))))
        paths = [v[m][1] for m in sorted(v) if v[m][1]]
        if len(paths) >= 2:
            print('    bitbake-diffsigs %s %s' % (paths[0], paths[1]))
print('\ndiffering shared tasks: %d' % total)
EOF
	;;
*) usage ;;
esac
