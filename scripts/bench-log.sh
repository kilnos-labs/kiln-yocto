#!/bin/bash
# Record a benchmark measurement made outside tower-build.sh (Kiln's tests in
# kiln-testbuild, the Neptune qemu-image-test, release files timed inside a
# job) in /mnt/scratch/kiln-yocto/bench.log on the Tower, for
# scripts/build-times.py:
#   scripts/bench-log.sh SCENARIO MACHINE WALL_S RC [NOTE...]
# SCENARIO: cold-offline, empty-tmpdir, no-change, one-script, one-python,
# release-files, ad5x-tests, n4m-image-test. busy= is what else ran on the
# Tower right now (the builders' autobuild, tests, bitbake: "none" when
# idle); run it right after the measurement, or give BUSY=... yourself.
# BENCH_DATE=ISO-time records an older measurement (BUSY=unknown then).
set -euo pipefail
[ $# -ge 4 ] || { sed -n 2,12p "$0"; exit 2; }
s=$1 m=$2 w=$3 rc=$4; shift 4
case $s in
cold-offline|empty-tmpdir|no-change|one-script|one-python|release-files|ad5x-tests|n4m-image-test) ;;
*) echo "bench-log: unknown scenario $s" >&2; exit 2 ;;
esac
case $w in *[!0-9]*|'') echo "bench-log: WALL_S must be seconds" >&2; exit 2 ;; esac
note=$(printf '%s ' "$@" | tr '\t\n' '  ' | sed 's/ $//')
# shellcheck disable=SC2029
ssh unraid "bash -s -- $(printf '%q ' "$s" "$m" "$w" "$rc" "${BUSY:-}" "${BENCH_DATE:-}" "$note")" <<'EOF'
set -euo pipefail
s=$1 m=$2 w=$3 rc=$4 busy=$5 d=$6 note=$7
if [ -z "$busy" ]; then
	for c in kiln-builder kiln-testbuild; do
		docker ps -q -f name="^$c\$" | grep -q . || continue
		k=$(docker exec "$c" sh -c 'ps -eo stat=,args= | grep -v "^Z" | grep -cE "[a]utobuild|[a]d5x-test|[t]est_[a-z_]*\.(sh|py)|[b]itbake|[m]ake |[q]emu-"' 2>/dev/null)
		[ "${k:-0}" = 0 ] || busy="$busy$c:$k,"
	done
	busy=${busy%,}; busy=${busy:-none}
fi
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${d:-$(date -Is)}" "$s" "$m" "$w" "$rc" "$busy" "$note" \
	>> /mnt/scratch/kiln-yocto/bench.log
tail -1 /mnt/scratch/kiln-yocto/bench.log
EOF
