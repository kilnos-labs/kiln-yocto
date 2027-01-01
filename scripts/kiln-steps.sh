#!/bin/bash
# Kiln's own test list (tools/autobuild.sh test_all, then every test of
# tools/tests.list), several steps at once through Kiln's scheduler
# (tools/builder/sched.sh). Sourced in a prepared Kiln tree by
# scripts/kiln-tests.sh (PHASE=gate) and scripts/ad5x-test.sh (PHASE=images);
# the list itself is read from Kiln, so a new step joins by itself: in the
# gate, unless it is named in IMAGE_STEPS.
#   gate    the steps that read sources only, before any build
#   images  the steps that need the built images (IMAGE_STEPS)
# Uses: R (the Kiln tree), LOGD, SUMMARY, PHASE, SCRIPTS (this folder); for
# the images also O, OR, VER, NORM, EPOCH, SMOKE, QM and, when there, N4M
# (the Neptune's system image). Env: KILN_TEST_JOBS (default gate 10, images
# 6), ONLY (a regex of step names, for a repeat; the others count as not
# run), KEEP=1 (with ONLY: the other steps' results of this round stay and
# count), PROGRESS and ROUND (the build-status feed).
# Results: $LOGD/steps/NAME ("PASS secs" or "FAIL secs"), $LOGD/NAME.log,
# $SUMMARY; gate: $LOGD/early-ok once everything but EARLY_NOT has passed
# (the build may start then). Sets rc.

# Need a built image
IMAGE_STEPS=" root-password-images image moonraker wizard mcu make_swu recovery install plugin-repos-start boot-smoke web-ssh-ad5x web-ssh-neptune4max "
# Not run here: HelixScreen's unit tests (Kiln's builder), the Buildroot
# Neptune build and its QEMU test (meta-neptune4max's scripts/qemu-image-test.sh is this one's)
APART=" helixscreen neptune4max-build neptune4max-image "
# The long ones: still running while the build starts
EARLY_NOT=" ifs return-stock bootloader-install plugin-repos "

export KILN_TEST_JOBS=${KILN_TEST_JOBS:-$([ "$PHASE" = gate ] && echo 10 || echo 6)}
cd "$R" || exit 1
REPO=$R tag=$PHASE QUICK= SKIP_PURE= rc=0
RES=$LOGD/steps
[ -n "${KEEP:-}" ] && [ -n "${ONLY:-}" ] || rm -rf "$RES" "$LOGD/early-ok"
mkdir -p "$RES"
TIMES=$SCRIPTS/kiln-steps.times
declare -A SECS=()
while read -r n_ s_ _; do case $n_ in ''|'#'*) ;; *) SECS[$n_]=$s_ ;; esac; done < "$TIMES"

say() { echo "$(date '+%F %T') $*" | tee -a "$SUMMARY"; }
ver() { echo "${VER:-dev}"; }
binfmt_check() { :; }	# checked once, by the caller
STEP_NAMES=()

progress_all() {	# CURRENT
	local t=$PROGRESS.tmp.$BASHPID d f
	d=$(find "$RES" -type f | wc -l) f=$(grep -ls '^FAIL' "$RES"/* 2>/dev/null | wc -l)
	printf '{"round": "%s", "steps_total": %d, "steps_done": %d, "current": "%s", "failed": %d, "updated": "%s"}\n' \
		"$ROUND" "${#STEP_NAMES[@]}" "$d" "$1" "$f" "$(date -Is)" > "$t" 2>/dev/null &&
		chmod 0644 "$t" && mv -f "$t" "$PROGRESS" || rm -f "$t"
}

# One step: its log, its time, and a limit of 4 times its usual time (at
# least 10 min; 30 min for a step without a usual time)
run_test() {	# TAG NAME CMD...
	local n=$2 s w lim st=PASS n_
	shift 2
	lim=$(( ${SECS[$n]:-450} * 4 )); [ "$lim" -ge 600 ] || lim=600
	progress_all "$n"
	s=$(date +%s)
	# Its own ptys: a test that hangs up a fake serial port frees that pty's
	# number, and a test beside it could get it (they read each other's data)
	(cd "$R" && timeout -k 30 "$lim" unshare -m sh -c '
		mount -t devpts -o newinstance,ptmxmode=0666,mode=0620 devpts /dev/pts &&
		mount --bind /dev/pts/ptmx /dev/ptmx && exec "$@"' sh "$@") > "$LOGD/$n.log" 2>&1; w=$?
	s=$(( $(date +%s) - s ))
	[ $w -eq 0 ] || st=FAIL
	[ $w -ne 124 ] || echo "kiln-steps: stopped after $lim s" >> "$LOGD/$n.log"
	echo "$st $s" > "$RES/.$n" && mv "$RES/.$n" "$RES/$n"
	echo "$st $n ${s}s$([ $st = PASS ] || echo " (log: $LOGD/$n.log)")" | tee -a "$SUMMARY"
	progress_all ""
	if [ "$PHASE" = gate ]; then
		for n_ in "${STEP_NAMES[@]}"; do
			case $EARLY_NOT in *" $n_ "*) continue ;; esac
			grep -qs '^PASS' "$RES/$n_" || { n_=; break; }
		done
		[ -z "$n_" ] || : > "$LOGD/early-ok"
	fi
	[ $st = PASS ]
}

. tools/builder/sched.sh
eval "$(declare -f job | sed '1s/^job /sched_job /')"
eval "$(declare -f sched_end | sed '1s/^sched_end /sched_run /')"
eval "$(awk '/^step\(\)/{p=1} p{print} /^}/{if(p) exit}' tools/autobuild.sh)"

job() {	# Kiln's options, only this phase's steps, the longest first
	local o=() want=gate
	while [[ ${1:-} == --* ]]; do
		case $1 in
		--long) shift 2 ;;
		--after)	# a step that isn't run now isn't waited for
			case " ${STEP_NAMES[*]} " in *" $2 "*) o+=("$1" "$2") ;; esac
			shift 2 ;;
		*) o+=("$1"); shift ;;
		esac
	done
	case $APART in *" $1 "*) echo "  apart $1" >> "$SUMMARY"; return 0 ;; esac
	case $IMAGE_STEPS in *" $1 "*) want=images ;; esac
	[ "$want" = "$PHASE" ] || return 0
	if [ -n "${ONLY:-}" ] && ! printf '%s\n' "$1" | grep -qxE "$ONLY"; then
		echo "  not run $1 (ONLY)" >> "$SUMMARY"; return 0
	fi
	STEP_NAMES+=("$1")
	[ ! -f "$RES/$1" ] || mv -f "$LOGD/$1.log" "$LOGD/$1.first.log"
	rm -f "$RES/$1"
	[ "${SECS[$1]:-0}" -le 0 ] || o+=(--long "${SECS[$1]}")
	sched_job "${o[@]}" "$@"
}
# The update file as released (release-normalize.py): the recovery's test
# installs what ships
swu_job() {
	mkdir -p "$LOGD/swu"
	run_test "$1" make_swu sh -c "tools/make_swu.sh -r buildroot/output/images/rootfs.squashfs -K -V '$(ver)' --both -o '$LOGD/swu/test.swu' && python3 -I '$NORM' $EPOCH '$LOGD/swu/test.swu'"
}
install_job() { run_test "$1" install tools/test_install.sh; }

# Steps of our own, queued before the scheduler starts
sched_end() {
	local f p seen=" " mcu=() o
	if [ "$PHASE" = gate ]; then
		# Each test of tools/tests.list once (the printers share most of them)
		for p in $(python3 tools/check_printers.py --list); do
			for f in $(sh tools/test_printer.sh --list "$p"); do
				case $seen in *" $f "*) continue ;; esac
				seen+="$f "
				# These build in firmware/builds/: one after another
				o=()
				if grep -qE 'firmware/builds|build_mcu\.sh' "tools/$f"; then
					[ ${#mcu[@]} -eq 0 ] || o=(--after "${mcu[-1]}")
					mcu+=("list-${f%.*}")
				fi
				step "${o[@]}" "list-${f%.*}" sh tools/test_printer.sh --only "$f" "$p"
			done
		done
	else
		step boot-smoke sh -c "'$SMOKE' buildroot/output/target '$QM' && '$SMOKE' buildroot/output-recovery/target '$QM'"
		step plugin-repos-start env KILN_PLUGIN_REPOS=start tools/test_plugin_repos.sh
		step web-ssh-ad5x bash "$SCRIPTS/web-ssh-smoke.sh" "$(realpath "$O/images/rootfs.squashfs")" "$QM" "$R" "$LOGD/smoke-ad5x"
		if [ -f "${N4M:-}" ]; then
			step web-ssh-neptune4max bash "$SCRIPTS/web-ssh-smoke.sh" "$N4M" "$(command -v qemu-aarch64-static)" "$R" "$LOGD/smoke-neptune4max"
		else
			say "FAIL web-ssh-neptune4max (no Neptune image: ${N4M:-not given})"; rc=1
		fi
	fi
	echo "$PHASE: ${#STEP_NAMES[@]} steps, $KILN_TEST_JOBS at once"
	sched_run
}
[ "$PHASE" = gate ] && export KILN_PLUGIN_REPOS=tests
eval "$(awk '/^test_all\(\)/{p=1} p{print} /^}/{if(p) exit}' tools/autobuild.sh)"
t0_=$(date +%s)
test_all "$tag" || rc=1
# Every step has a result, and none failed: anything else is a failure
for n_ in "${STEP_NAMES[@]}"; do
	grep -qs '^PASS' "$RES/$n_" || rc=1
done
! grep -qs '^FAIL' "$RES"/* || rc=1	# KEEP: a kept result too
[ "${#STEP_NAMES[@]}" -gt 0 ] || { say "FAIL no steps in this phase"; rc=1; }
echo "$PHASE: $(grep -ls '^PASS' "$RES"/* | wc -l) passed, $(grep -ls '^FAIL' "$RES"/* | wc -l) failed of $(find "$RES" -type f | wc -l)${KEEP:+ (again: ${STEP_NAMES[*]})}, $(( $(date +%s) - t0_ ))s" | tee -a "$SUMMARY"
progress_all end
