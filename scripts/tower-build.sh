#!/bin/bash
# Run a kas command for this repo on the Tower, in the pinned kas container.
#   scripts/tower-build.sh build kas/qemuarm64.yml
#   scripts/tower-build.sh shell kas/x.yml -c "bitbake -e ..."
# Waits while the release builder (kiln-builder) or the test builder
# (kiln-testbuild) runs autobuild (zombies not counted). Data on
# /mnt/scratch/kiln-yocto (tmp, sstate, downloads, hashserv, work, src).
# Appends start/end, wall time and disk use to /mnt/scratch/kiln-yocto/runs.log;
# the END line also has tasks=ATTEMPTED/RUN/SSTATE/FAILED (bitbake's "Tasks
# Summary" and "Sstate summary" of every bitbake run of this job, summed:
# tasks attempted, run, reused from sstate, failed; a run that logged an
# ERROR and stopped before any summary, a parse error, counts as one
# failed; bb=N runs with a summary). FAILED is the build's result: a job's
# exit code is its script's. While it runs, progress/build.json (below), busy= (the Kiln
# builder's and test builder's work at start and end: autobuild, tests,
# bitbake; "busy=none" when idle, else not comparable) and, with BENCH=NAME
# in the environment, bench=NAME (a benchmark scenario, scripts/build-times.py).
set -euo pipefail
KAS_IMAGE=ghcr.io/siemens/kas/kas@sha256:4b210b0be3c887875973c4f4c35470b4ecf3edd2346c9de1bdd33feae5b86e94 # kas 5.5
ROOT=/mnt/scratch/kiln-yocto
HERE=$(cd "$(dirname "$0")/.." && pwd)
NAME=${KILN_YOCTO_NAME:-kiln-yocto-build}
# The Kiln OS tree: kas checks it out (repo kiln-os in kas/common.yml, one
# pinned commit) from a bare mirror on the scratch pool, file:// only (no
# Gitea, no credentials in builds). A commit the mirror lacks is brought from
# the local Kiln tree as a git bundle (KILN_REF and the version tags it
# reaches), fetched into the mirror on the Tower
KILN_TREE=${KILN_TREE:-$HOME/.cache/kiln-tmp/wt-n4m-merged}
# The build machine's kiln-os repo: kas/common.yml names the public
# repository; here the Kiln tree comes from the mirror below instead. A kas
# file kept outside this repository (not published) sets kiln-os's url
# (file:///scratch/kiln-mirror/kiln-os.git), branch and commit. It is copied
# into the build's copy as kas/local/tower.yml and goes in right after the
# first kas file of the command line (the container's kas command only; the
# log keeps the command as given), so a release's kas file after it still
# pins its own commit
KILN_TOWER_KAS=${KILN_TOWER_KAS:-$HOME/.config/kiln-yocto/tower.yml}
TOWER_KAS=kas/local/tower.yml MIRRORS_KAS=kas/local/mirrors.yml
[ -f "$KILN_TOWER_KAS" ] || { echo "tower-build: no $KILN_TOWER_KAS (the build machine's kiln-os url, branch and commit, kept outside this repository)" >&2; exit 1; }
# The printers' repositories (kas/printers.yml) come from mirrors beside
# kiln-os's: kas/local/mirrors.yml, written below, gives kas their file://
# urls (overrides: only for a repository the build names), and their pinned
# commits are brought there first, from a clone in KILN_REPOS/NAME when it has
# the commit on the pin's branch, else from the pin's public URL
KILN_REPOS=${KILN_REPOS:-}
# The commits this command line builds: kas/common.yml's and its includes',
# the local kas file's, or the last kas file's that sets its own (a release's)
KASFILES=
for a in "$@"; do
	case $a in *' '*) ;; *.yml|*.yml:*)
		p=${a%%:*}; KASFILES=$p:$KILN_TOWER_KAS${a#"$p"}; break ;;
	esac
done
PINS=$("$HERE/scripts/pins.py" "${KASFILES:-kas/common.yml:$KILN_TOWER_KAS}")
PRINTERS=$("$HERE/scripts/pins.py" --printers "${KASFILES:-kas/common.yml:$KILN_TOWER_KAS}")
read -r _ _ KILN_BRANCH KILN_COMMIT <<< "$(grep '^kiln-os ' <<< "$PINS")"
KILN_REF=${KILN_REF:-$KILN_BRANCH}
[[ $KILN_COMMIT =~ ^[0-9a-f]{40}$ ]] || { echo "tower-build: no kiln-os commit (40 hex) in the kas files: '$KILN_COMMIT'" >&2; exit 1; }
# Source mirror (keepers, storage pool): read-only in builds; KILN_MIRROR_MODE=rw
# for the run that fills it
SRCMIRROR=/mnt/storage/kiln-yocto/downloads-mirror
# Docker network: kiln-yocto (the hash server, and the internet for fetches);
# kiln-yocto-offline is internal (the hash server only, no route out)
NET=${KILN_YOCTO_NET:-kiln-yocto}

# Wait while the release builder (kiln-builder) or the test builder
# (kiln-testbuild, when its container is up) runs autobuild. Zombie
# processes don't count (ps stat Z: an autobuild that ended but wasn't
# reaped). Checked before the copy and again right before the container
# starts, so a builder run that began in between is waited for too
builders_idle() {
	ssh unraid 'n=0; for c in kiln-builder kiln-testbuild; do
		docker ps -q -f name="^$c\$" | grep -q . || continue
		k=$(docker exec "$c" sh -c "ps -eo stat=,args= | grep -v \"^Z\" | grep -c \"[a]utobuild\" || true")
		[ "${k:-0}" = 0 ] || { echo "$c: $k" >&2; n=$((n + k)); }
	done; echo $n'
}
wait_idle() {
	local busy
	while :; do
		busy=$(builders_idle)
		[ "$busy" = 0 ] && return 0
		echo "Kiln builder busy ($busy autobuild processes), waiting"; sleep 30
	done
}
wait_idle

if [ -f "$HERE/.git" ]; then
	# A git worktree: its .git is a file naming a folder the container
	# can't see, and kas then finds no repository (includes resolved from
	# kas/, "kas/kas/common.yml"). The copy gets a repository of its own:
	# a clone of the worktree's branch (HEAD and index as the worktree's
	# commit; the files themselves are the worktree's, as they are)
	g=$(mktemp -d)
	git clone -q --no-hardlinks "$HERE" "$g/r"
	ssh unraid "[ ! -f $ROOT/src/.git ] || rm -f $ROOT/src/.git"
	rsync -a --delete --exclude 'scratch*/' --exclude /.git "$HERE/" "unraid:$ROOT/src/"
	rsync -a --delete "$g/r/.git/" "unraid:$ROOT/src/.git/"
	rm -rf "$g"
else
	ssh unraid "[ ! -f $ROOT/src/.git ] || rm -f $ROOT/src/.git"
	rsync -a --delete --exclude 'scratch*/' "$HERE/" "unraid:$ROOT/src/"
fi
ssh unraid "mkdir -p $ROOT/src/kas/local"
scp -q "$KILN_TOWER_KAS" "unraid:$ROOT/src/$TOWER_KAS"
"$HERE/scripts/kiln-mirror.sh" "$KILN_TREE" "$KILN_REF" "$KILN_COMMIT"
mirrors='header:
  version: 23
overrides:
  repos:
'
while read -r name url branch commit; do
	[ -n "$name" ] || continue
	tree=$KILN_REPOS/$name
	[ -n "$KILN_REPOS" ] && git -C "$tree" merge-base --is-ancestor "$commit" "$branch" 2>/dev/null || tree=$url
	"$HERE/scripts/kiln-mirror.sh" "$tree" "$branch" "$commit" "$name" < /dev/null
	mirrors+="    $name:
      url: \"file:///scratch/kiln-mirror/$name.git\"
"
done <<< "$PRINTERS"
# KILN_ASSEMBLE=1 (off by default): the printers' own files of the Kiln tree
# from their repositories (scripts/kiln-assemble.sh), the result in kiln-os's
# mirror as one more commit, which kas then takes instead of the pinned one
if [ "${KILN_ASSEMBLE:-}" = 1 ]; then
	g=$(mktemp -d); trap 'rm -rf "$g"' EXIT
	mkdir "$g/repos"; own=()
	while read -r name url branch commit; do
		tree=$KILN_REPOS/$name
		[ -n "$KILN_REPOS" ] && git -C "$tree" merge-base --is-ancestor "$commit" "$branch" 2>/dev/null || tree=$url
		git -c credential.helper= clone -q --bare "$tree" "$g/repos/$name" < /dev/null
		own+=("$name=$commit")
	done <<< "$PRINTERS"
	a=$("$HERE/scripts/kiln-assemble.sh" "$g/kiln" "$KILN_TREE" "$KILN_COMMIT" "$g/repos" "${own[@]}")
	read -r branch commit <<< "$a"
	if [ "$branch" != - ]; then
		"$HERE/scripts/kiln-mirror.sh" "$g/kiln" "$branch" "$commit"
		mirrors+="    kiln-os:
      branch: $branch
      commit: $commit
"
		KILN_COMMIT=$commit
	fi
	rm -rf "$g"; trap - EXIT
	echo "tower-build: Kiln tree $commit"
fi
printf '%s' "$mirrors" | ssh unraid "cat > $ROOT/src/$MIRRORS_KAS"
ssh unraid "docker ps -q -f name='^kiln-yocto-hashserv\$' | grep -q . && mkdir -p $SRCMIRROR" ||
	{ echo "tower-build: the hash server (container kiln-yocto-hashserv) is not running" >&2; exit 1; }

wait_idle
ssh unraid "bash -s -- $(printf '%q ' "$NAME" "$KAS_IMAGE" "$ROOT" "$KILN_COMMIT" "$NET" "$SRCMIRROR:/mirror:${KILN_MIRROR_MODE:-ro}" "${BENCH:--}" "$@")" <<'EOF'
set -uo pipefail
NAME=$1 IMG=$2 ROOT=$3 KC=$4 NET=$5 SM=$6 BENCH=$7; shift 7
mkdir -p "$ROOT/work" && chown 1000:100 "$ROOT/work"
# Other work on the Tower (not comparable times): the builders' autobuild,
# test scripts, bitbake, make, qemu (zombies not counted)
tower_busy() {
	local c k out=
	for c in kiln-builder kiln-testbuild; do
		docker ps -q -f name="^$c\$" | grep -q . || continue
		k=$(docker exec "$c" sh -c 'ps -eo stat=,args= | grep -v "^Z" | grep -cE "[a]utobuild|[a]d5x-test|[t]est_[a-z_]*\.(sh|py)|[b]itbake|[m]ake |[q]emu-"' 2>/dev/null)
		[ "${k:-0}" = 0 ] || out="$out$c:$k,"
	done
	echo "${out:-none}" | sed 's/,$//'
}
MARK=$ROOT/work/.run-start.$$
touch "$MARK"
busy0=$(tower_busy)
start=$(date +%s)
B=; [ "$BENCH" = - ] || B=" bench=$BENCH"
JOB=$(date -Is)
echo "$JOB START kiln=$KC net=$NET$B $*" >> "$ROOT/runs.log"
# Progress for the build-status feed: $ROOT/progress/build.json, about
# every 10 s while the job runs, written whole (tmp + rename), 0644 in a
# 0755 folder. job: the START time above; kas: the job's kas file(s);
# phase: parse (no task started yet), run, end; done/total: bitbake's
# latest "Running task N of M" in this job's newest console log
# (TMPDIR/log/cooker), setscene: true while that line was a setscene task
# (reused from sstate, a count of its own). A job with several bitbake
# runs (build-sysroots after the image, ...) shows the newest one
KAS=
for a in "$@"; do case $a in *.yml|*.yml:*) KAS=$a; break ;; esac; done
PROG=$ROOT/progress
mkdir -p "$PROG" && chown 1000:100 "$PROG" && chmod 0755 "$PROG"	# the kas container (uid 1000) writes the Neptune test's n4m-test.json here
progress_write() {	# PHASE DONE TOTAL SETSCENE [RC]
	local t=$PROG/.build.json.$$ x=
	[ -z "${5:-}" ] || x=", \"rc\": $5"
	printf '{"job": "%s", "kas": "%s", "phase": "%s", "done": %d, "total": %d, "setscene": %s, "updated": "%s"%s}\n' \
		"$JOB" "$KAS" "$1" "$2" "$3" "$4" "$(date -Is)" "$x" > "$t" && chmod 0644 "$t" && mv -f "$t" "$PROG/build.json"
}
progress_loop() {
	local l m d=0 n=0 ss=false ph
	while :; do
		l=$(find "$ROOT/tmp" -maxdepth 6 -path '*/log/cooker/*' -type f -name '*.log' -newer "$MARK" \
			-printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
		ph=parse
		if [ -n "$l" ]; then
			m=$(tail -c 262144 "$l" 2>/dev/null | grep -aoE 'Running (setscene )?task [0-9]+ of [0-9]+' | tail -1)
			if [ -n "$m" ]; then
				ph=run
				case $m in *setscene*) ss=true ;; *) ss=false ;; esac
				set -- $m; d=${*: -3:1}; n=${*: -1}
			fi
		fi
		progress_write "$ph" "$d" "$n" "$ss"
		sleep 10
	done
}
progress_loop > /dev/null 2>&1 &
PROGPID=$!
# The test container only (owner, 2026-12-15): Kiln's qemu-user tests run in
# bwrap sandboxes, which need user namespaces; Docker's default seccomp and
# AppArmor profiles refuse them. This opt-out, never --privileged
SEC=()
# At most this many CPUs' time for the build; the other 4 stay free
CPUS=12
[ "$NAME" = kiln-yocto-qemu ] && SEC=(--security-opt seccomp=unconfined --security-opt apparmor=unconfined)
# kas/local/tower.yml (the build machine's kiln-os) after the first kas file,
# mirrors.yml after the last: whatever url a kas file gives, the container
# takes the printers' repositories from the mirrors
KARGS=() first=1
for a in "$@"; do
	if [ -n "$first" ]; then case $a in *' '*) ;; *.yml|*.yml:*) a=${a%%:*}:kas/local/tower.yml${a#"${a%%:*}"}:kas/local/mirrors.yml; first= ;; esac; fi
	KARGS+=("$a")
done
docker run --rm --cpus="$CPUS" --name "$NAME" --user root --network "$NET" "${SEC[@]}" \
	-e USER_ID=1000 -e GROUP_ID=100 -e KAS_WORK_DIR=/scratch/work -e KAS_BUILD_DIR=/scratch/work/build \
	-v "$ROOT:/scratch" -v "$ROOT/src:/repo:ro" -v "$SM" -w /repo \
	--entrypoint nice "$IMG" -n 19 ionice -c3 /container-entrypoint "${KARGS[@]}"
rc=$?
kill "$PROGPID" 2>/dev/null; wait "$PROGPID" 2>/dev/null
end=$(date +%s)
# the pool's use, not du of the folders: that walk took minutes after every job
disk=$(df -h --output=used,avail "$ROOT" 2>/dev/null | awk 'NR == 2 { print "used=" $1 " free=" $2 }')
# bitbake's own summaries (BB_CONSOLELOG, TMPDIR/log/cooker/MACHINE/*.log)
# of the runs this job made
tasks=$(find "$ROOT/tmp" -maxdepth 6 -path '*/log/cooker/*' -type f -name '*.log' -newer "$MARK" 2>/dev/null |
	xargs -r awk '
		FNR == 1 { if (FILENAME != prev && prev != "" && err[prev] && !sum[prev]) f++; prev = FILENAME }
		/Tasks Summary: Attempted/ {
			n++; sum[FILENAME] = 1
			for (i = 1; i <= NF; i++) { if ($i == "Attempted") a += $(i + 1); if ($i == "which") s += $(i + 1) }
			if (match($0, /and [0-9]+ failed/)) { split(substr($0, RSTART, RLENGTH), w, " "); f += w[2] }
		}
		/^ERROR: / { err[FILENAME] = 1 }
		/^Sstate summary:/ { for (i = 1; i <= NF; i++) if ($i == "Local" || $i == "Mirrors") m += $(i + 1) }
		END {
			if (prev != "" && err[prev] && !sum[prev]) f++
			if (n || f) printf "tasks=%d/%d/%d/%d bb=%d", a, a - s, m, f, n; else printf "tasks=- bb=0"
		}')
# The failed tasks, for the build-status feed: progress/failures.jsonl, one
# line per job that had any: "recipe:do_task", and the last plain line of the
# first failed task's log (no quotes or backslashes, so it needs no escaping)
clogs=$(find "$ROOT/tmp" -maxdepth 6 -path '*/log/cooker/*' -type f -name '*.log' -newer "$MARK" 2>/dev/null)
fails=$(printf '%s\n' "$clogs" |
	xargs -r sed -nE 's/^ERROR: Task \((.*\/)?([^/_:]+)(_[^/:]*)?\.bb:(do_[a-z_]+)\) failed.*/"\2:\4"/p' | sort -u | paste -sd,)
if [ -n "$fails" ]; then
	tlog=$(printf '%s\n' "$clogs" | xargs -r sed -n 's/^ERROR: Logfile of failure stored in: //p' | head -1)
	why=$(tail -n 200 "$ROOT/${tlog#/scratch/}" 2>/dev/null | grep -avE '^(DEBUG|NOTE|WARNING): |^[[:space:]]*$' |
		tail -n 1 | LC_ALL=C tr -d '"\\' | LC_ALL=C tr -c '[:print:]' ' ' | cut -c1-300)
	printf '{"job": "%s", "steps": [%s], "error": "%s"}\n' "$JOB" "$fails" "$why" >> "$PROG/failures.jsonl"
	chmod 0644 "$PROG/failures.jsonl"
fi
rm -f "$MARK"
# the job's end: its last counts, phase end, the exit code
pd=$(sed -n 's/.*"done": \([0-9]*\).*/\1/p' "$PROG/build.json" 2>/dev/null); pt=$(sed -n 's/.*"total": \([0-9]*\).*/\1/p' "$PROG/build.json" 2>/dev/null)
ps_=$(sed -n 's/.*"setscene": \([a-z]*\).*/\1/p' "$PROG/build.json" 2>/dev/null)
progress_write end "${pd:-0}" "${pt:-0}" "${ps_:-false}" "$rc"
busy1=$(tower_busy)
busy="busy=$busy0"; [ "$busy1" = "$busy0" ] || busy="busy=$busy0>$busy1"
echo "$(date -Is) END rc=$rc wall=$((end - start))s $tasks $busy$B $* | disk: $disk" >> "$ROOT/runs.log"
tail -1 "$ROOT/runs.log"
exit $rc
EOF
