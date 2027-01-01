#!/bin/bash
# A Kiln OS release from one Kiln commit, in one command; stops at the first
# failure, publishes nothing:
#   scripts/release.sh VERSION COMMIT [--trial] [--from STEP] [--repro]
# Steps:
#   gate      every source-only Kiln test (scripts/kiln-tests.sh gate); the
#             build starts once all but the four longest have passed, and
#             those go on beside it
#   ad5x, neptune4max, then each printer of scripts/printers.sh (creator5)
#             the image builds
#   images    at the same time: the tests on the images in kiln-testbuild,
#             and in the kas container the Neptune's QEMU and vendor-free
#             tests, then the stage (--repro: then a second build, compared)
#   check     the staged files are the tested images
#   install   the stage into the publishing builder's folder and
#             $INSTALL_CHECK VERSION (installs on the owner's printers)
# --trial: ends after check; the stage is staged/trial-VERSION.
# --from STEP: ad5x, neptune4max, creator5, images, check or install, in the last round
# of this version and commit; what ran before must have passed.
# kas/release-VERSION.yml must name VERSION and COMMIT; without one it is
# written here, with the commit of every other repository too (kas/printers.yml's
# and the upstream layers'), so a later pin doesn't change it. The printers'
# commits in it are the ones COMMIT's tools/printer-repos.toml names, whatever
# kas/printers.yml has: that copy moves with the public kiln-os, after the
# publish (docs/releases.md, "After the publish").
# KILN_REPOS: a folder with clones of the printers' repositories; without it
# they come from GitHub. COMMIT comes
# from KILN_TREE (KILN_REF, default master).
# Times: $OUT/times.txt (OUT: ~/.cache/kiln-release/ROUND).
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); cd "$HERE" || exit 1
V=${1:?VERSION} COMMIT=${2:?COMMIT}; shift 2
TRIAL='' FROM=gate REPRO=''
while [ $# -gt 0 ]; do
	case $1 in
	--trial) TRIAL=1 ;;
	--repro) REPRO=1 ;;
	--from) FROM=${2:?STEP}; shift ;;
	*) echo "release: $1?" >&2; exit 2 ;;
	esac
	shift
done
export KILN_TREE=${KILN_TREE:?the local Kiln tree} KILN_REF=${KILN_REF:-master}
. scripts/printers.sh
ALL="gate ad5x neptune4max $(printer_ids)images check install"
case " $ALL " in *" $FROM "*) ;; *) echo "release: no step $FROM ($ALL)" >&2; exit 2 ;; esac
[[ $V =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.?[0-9]+)?$ ]] || { echo "release: bad version $V" >&2; exit 2; }
COMMIT=$(git -C "$KILN_TREE" rev-parse --verify -q "$COMMIT^{commit}") || { echo "release: no such commit in $KILN_TREE" >&2; exit 2; }
# What Kiln's release.sh refuses when it stages, after the builds: a name
# without the dot after v1.3.1 (-rcN), and no CHANGELOG section for VERSION
d=$(mktemp -d)
git -C "$KILN_TREE" show "$COMMIT:tools/release_version.py" > "$d/rv.py" && git -C "$KILN_TREE" show "$COMMIT:CHANGELOG.md" > "$d/CHANGELOG.md" &&
	python3 -I "$d/rv.py" rc "$V" && python3 -I "$d/rv.py" notes "$V" "$d/CHANGELOG.md"
r=$?; rm -rf "$d"; [ $r = 0 ] || exit 2
[[ ${KILN_PIN_BACK:-} =~ ^[a-z0-9\ -]*$ ]] || { echo "release: bad KILN_PIN_BACK" >&2; exit 2; }
KAS=kas/release-$V.yml
BASE=$V-${COMMIT:0:8}
YT=/mnt/scratch/kiln-testbuild/yocto-tests
STAGE=staged/${TRIAL:+trial-}$V
say() { echo "$(date '+%H:%M:%S') $*" | tee -a "$OUT/release.log"; }
stop() { say "STOPPED: $*"; event stop "${*%% (*}"; exit 1; }
event() {	# RESULT [STEP]: the run's end for the build-status feed, once it has begun
	local t=false f=''; [ -z "$TRIAL" ] || t=true
	[ -n "${BEGUN:-}" ] || return 0
	case ${2:-} in
	gate) f=$(rsh "cat $L/gate/summary.txt" 2>/dev/null) ;;
	*images*) f=$(rsh "cat $L/images/summary.txt" 2>/dev/null) ;;
	esac
	f=$(echo "$f" | sed -nE 's/^ *FAIL ([A-Za-z0-9_.-]+).*/"\1"/p' | sort -u | head -8 | paste -sd,)
	printf '{"at": "%s", "round": "%s", "version": "%s", "trial": %s, "result": "%s", "step": "%s", "failed": [%s]}\n' \
		"$(date -Is)" "$ROUND" "$V" "$t" "$1" "${2:-}" "$f" |
		ssh unraid 'cat >> /mnt/scratch/kiln-yocto/progress/release.jsonl' || true
}
rsh() { ssh -n unraid "$@"; }

# The round's folder: a new one for a new run, the last one for --from
n=1; while rsh "[ -e $YT/$BASE-$n ]"; do n=$((n + 1)); done
[ "$FROM" = gate ] || n=$((n - 1))
[ "$n" -ge 1 ] || { echo "release: no round of $BASE to go on with" >&2; exit 1; }
ROUND=$BASE-$n
OUT=$HOME/.cache/kiln-release/$ROUND; mkdir -p "$OUT"
START=$(date +%s)
took() { echo "$1 $(( $(date +%s) - $2 ))" >> "$OUT/times.txt"; say "$1: $(( $(date +%s) - $2 )) s"; }

# --- before anything runs
# The printers' commits are decided in COMMIT's tools/printer-repos.toml;
# PINNED: the repositories it names (none: their files are still in kiln-os)
f=$(git -C "$KILN_TREE" ls-tree "$COMMIT" tools/printer-repos.toml) || exit 1
MANIFEST=; [ -z "$f" ] || MANIFEST=$(git -C "$KILN_TREE" show "$COMMIT:tools/printer-repos.toml") || exit 1
# an earlier trial's, for another commit (a release's is in git)
[ -z "$TRIAL" ] || git ls-files --error-unmatch "$KAS" > /dev/null 2>&1 || rm -f "${KAS:?}"
chains=(kas/ad5x.yml kas/neptune4max.yml)
for p in $(printer_ids); do chains+=("kas/$p.yml"); done
if [ ! -f "$KAS" ]; then
	pins=$(scripts/pins.py --overrides-from - "${chains[@]}" <<< "$MANIFEST") || exit 1
	cat > "$KAS" <<KASEOF
header:
  version: 23
  includes:
    - kas/legal-info.yml

# Kiln OS $V (AD5X, Elegoo Neptune 4 Max; $(printer_ids)), written by
# scripts/release.sh: the version every image and update file names, the
# archiver for the licences and sources, the Kiln commit in place of
# kas/common.yml's, and every other repository's commit. To build it again:
# the kiln-yocto commit named in the release's yocto-build.txt, or the one
# that added this file (docs/releases.md).
repos:
  kiln-os:
    branch: $KILN_REF
    commit: $COMMIT

$pins

local_conf_header:
  release: |
    KILN_VERSION = "$V"
KASEOF
	[ -n "$TRIAL" ] || git add "$KAS"
fi
grep -q "commit: $COMMIT" "$KAS" && grep -q "KILN_VERSION = \"$V\"" "$KAS" || { echo "release: $KAS is not $V at $COMMIT" >&2; exit 1; }
# Each repository's commit is the file's own, not kas/common.yml's of the day
while read -r name _ _ commit; do
	[ "$name" = kiln-os ] || grep -A2 "^    $name:\$" "$KAS" | grep -q "^      commit: $commit\$" ||
		{ echo "release: $KAS does not pin $name" >&2; exit 1; }
done < <(scripts/pins.py "${chains[@]/%/:$KAS}")
PINNED=$(scripts/pins.py --check - "${chains[@]/%/:$KAS}" <<< "$MANIFEST") || exit 1
PINNED=${PINNED//$'\n'/ }
if [ "$FROM" = gate ]; then
	rsh "docker exec kiln-builder pgrep -f tools/[a]utobuild.sh" > /dev/null && stop "the release builder is running"
	rsh "docker exec kiln-testbuild pgrep -f '[k]iln-tests.sh|[a]d5x-test'" > /dev/null && stop "another test round is running"
	rsh "[ ! -e /mnt/scratch/kiln-yocto/$STAGE ]" || stop "$STAGE exists already"
	[ -z "$(git -C "$KILN_TREE" tag -l "$V")" ] || stop "$V is already a tag"
	last=$(git -C "$KILN_TREE" describe --tags --abbrev=0 --match 'v[0-9]*' "$COMMIT")
	# -rc.N sorts before its release: a "~" for the "-"
	[ "$(printf '%s\n' "$last" "$V" | tr - '~' | sort -V | tail -1)" = "$(echo "$V" | tr - '~')" ] || stop "$V is older than $last"
	# What Kiln's release.sh checks of the pins when it stages (on main, not
	# back, their files clean, their lines in CHANGELOG.md), before the builds
	if [ -n "$PINNED" ]; then
		d=$(mktemp -d)
		r=${KILN_REPOS:-$d/repos}; mkdir -p "$d/repos"; back=()
		for p in ${KILN_PIN_BACK:-}; do back+=(--allow-back "$p"); done
		git clone -q --shared --no-checkout "$KILN_TREE" "$d/kiln" &&
			git -C "$d/kiln" -c advice.detachedHead=false checkout -q "$COMMIT" &&
			{ [ -n "${KILN_REPOS:-}" ] || python3 "$d/kiln/tools/release_repos.py" fetch --repos "$r"; } &&
			python3 "$d/kiln/tools/release_repos.py" check --repos "$r" --prev "$last" --version "$V" "${back[@]}"
		r=$?; rm -rf "$d"
		[ $r = 0 ] || stop "the printers' repositories (KILN_PIN_BACK=\"NAME ...\": pins that may go back)"
	fi
	scripts/kiln-mirror.sh "$KILN_TREE" "$KILN_REF" "$COMMIT" || stop "the Kiln mirror"
	[ -z "$PINNED" ] || scripts/pins.py --printers "${chains[@]/%/:$KAS}" | scripts/kiln-mirror.sh --pins || stop "the printers' mirrors"
fi
say "$V at ${COMMIT:0:8}, round $ROUND${TRIAL:+, trial}, from $FROM"
BEGUN=1

job() {	# JOB KASFILES
	local s; s=$(date +%s)
	${TRACE:+env "PS4=+\t " bash -x} "$HERE/scripts/tower-build.sh" shell "$2" -c "KILN_PIN_BACK='${KILN_PIN_BACK:-}' bash /repo/scripts/release-job.sh $1 $V $COMMIT /scratch/$STAGE" > "$OUT/$1.log" 2>&1
	local r=$?
	took "$1" "$s"
	grep -E '^  (ok|FAIL|bitbake|slot)|: (PASS|FAIL)$' "$OUT/$1.log"
	return $r
}
tests() {	# PHASE: start it in kiln-testbuild
	rsh "docker exec -d kiln-testbuild sh -c 'bash /work/yocto-tests/$ROUND/scripts/kiln-tests.sh $1 /work/yocto-tests/$ROUND > /work/yocto-tests/$ROUND/logs/$1.out 2>&1'"
}
L=$YT/$ROUND/logs
failed() {	# PHASE: has a step failed? (no answer over ssh: not known, so no)
	local k; k=$(rsh "cat $L/$1/steps/* 2>/dev/null | grep -c ^FAIL")
	[ "${k:-0}" -gt 0 ]
}
report() {	# PHASE
	rsh "grep -E '^FAIL|^[0-9: -]*FAIL|passed,' $L/$1/summary.txt; tail -3 $L/$1.out" | sort -u | sed 's/^/  /'
}
wait_tests() {	# PHASE: until it has ended; its result
	while ! rsh "[ -f $L/$1/done ]"; do sleep 10; done
	report "$1"
	[ "$(rsh "cat $L/$1/done")" = 0 ]
}
# The steps that run beside the first builds (kiln-steps.sh EARLY_NOT) can
# fail because the computer is busy: the Mobileraker plugin's 39 timed prints
# at once did (2026-12-31). Those that failed run once more, alone, between
# two builds; a second failure stops the release. A step that failed before
# the first build began isn't repeated.
gate_again() {
	local only
	[ -z "${AGAIN:-}" ] && rsh "[ -f $L/gate/early-ok ]" || return 1
	AGAIN=1
	only=$(rsh "grep -l ^FAIL $L/gate/steps/*" | sed 's|.*/||' | paste -sd'|')
	[[ $only =~ ^[A-Za-z0-9_.|-]+$ ]] || return 1
	say "again, with nothing being built: ${only//|/, }"
	rsync -a --delete --exclude __pycache__ scripts/ "unraid:$YT/$ROUND/scripts/" || return 1
	rsh "rm -f $L/gate/done"
	rsh "docker exec -d -e KEEP=1 -e 'ONLY=$only' kiln-testbuild sh -c 'bash /work/yocto-tests/$ROUND/scripts/kiln-tests.sh gate /work/yocto-tests/$ROUND > /work/yocto-tests/$ROUND/logs/gate.out 2>&1'"
	wait_tests gate && say "passed when run again: ${only//|/, }"
}
gate_ok() {	# a failure in the gate, twice, stops the release between two jobs
	failed gate || return 0
	say "a gate test failed; waiting for the others, for the whole list"
	wait_tests gate || gate_again || stop "gate"
}
runs() {	# STEP: is it at or after --from?
	case " ${ALL#*"$FROM"} " in *" $1 "*) return 0 ;; esac; [ "$1" = "$FROM" ]
}

if runs gate; then
	s=$(date +%s)
	rsh "mkdir -p $YT" && ssh unraid "bash -s -- gate $ROUND $COMMIT $PINNED" < scripts/round-setup.sh || stop "round setup"
	rsync -a --delete --exclude __pycache__ scripts/ "unraid:$YT/$ROUND/scripts/" &&
		rsync -a --delete --exclude __pycache__ meta-kiln/lib/kiln/ "unraid:$YT/$ROUND/smoke-lib/kiln/" || stop "scripts"
	tests gate
	while ! rsh "[ -f $L/gate/early-ok ] || [ -f $L/gate/done ]"; do
		gate_ok
		sleep 5
	done
	rsh "[ -f $L/gate/early-ok ]" || { report gate; stop "gate"; }
	took gate-early "$s"
	GATE_START=$s
fi
[ "$FROM" = gate ] || gate_ok
if runs ad5x; then job ad5x "kas/ad5x.yml:$KAS" || stop "AD5X build ($OUT/ad5x.log)"; gate_ok; fi
if runs neptune4max; then job neptune4max "kas/neptune4max.yml:$KAS" || stop "Neptune build ($OUT/neptune4max.log)"; gate_ok; fi
for p in $(printer_ids); do
	if runs "$p"; then job "$p" "kas/$p.yml:$KAS" || stop "$p build ($OUT/$p.log)"; gate_ok; fi
done
if runs images; then
	s=$(date +%s)
	ssh unraid "bash -s -- images $ROUND" < scripts/round-setup.sh || stop "round setup"
	tests images
	r=	# the first of these that failed (kiln's bot has a name for each)
	KILN_YOCTO_NAME=kiln-yocto-qemu job neptune4max-test "kas/neptune4max.yml:$KAS" || r="neptune image test"
	[ -n "$r" ] || job stage "kas/neptune4max.yml:$KAS" || r=stage
	[ -n "$r" ] || [ -z "$REPRO" ] || job repro "kas/ad5x.yml:$KAS:kas/repro.yml" || r=repro
	wait_tests images || r=images
	took images-all "$s"
	[ -z "$r" ] || stop "$r (logs: $OUT, $L)"
fi
# Whatever --from left out: both test phases must have passed in this round
wait_tests gate || gate_again || stop "gate"
[ -z "${GATE_START:-}" ] || took gate-all-seen "$GATE_START"
wait_tests images || stop "images"
ssh unraid "bash -s -- $V /mnt/scratch/kiln-yocto/$STAGE $ROUND" < <(cat scripts/printers.sh scripts/staged-check.sh) || stop "staged-check"
ssh unraid "bash -s -- clean $ROUND" < scripts/round-setup.sh
if [ -n "$TRIAL" ]; then took total "$START"; say "TRIAL PASS: $STAGE is not for release"; event pass; exit 0; fi
if runs install; then
	s=$(date +%s)
	ssh unraid "bash -s -- $V" < scripts/stage-copy.sh || stop "copy to the builder"
	"${INSTALL_CHECK:?a script that installs a staged VERSION and checks it}" "$V" 2>&1 | tee "$OUT/install.log"
	[ "${PIPESTATUS[0]}" = 0 ] || stop "install check"
	took install "$s"
fi
took total "$START"
event pass
say "PASS: $V is staged and checked; publish it with Kiln's tools/kiln-build publish --legacy $V"
