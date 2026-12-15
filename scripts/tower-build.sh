#!/bin/bash
# Run a kas command for this repo on the Tower, in the pinned kas container.
#   scripts/tower-build.sh build kas/qemuarm64.yml
#   scripts/tower-build.sh shell kas/x.yml -c "bitbake -e ..."
# Waits while the release builder (kiln-builder) or the test builder
# (kiln-testbuild) runs autobuild (zombies not counted). Data on
# /mnt/scratch/kiln-yocto (tmp, sstate, downloads, hashserv, work, src).
# Appends start/end, wall time and disk use to /mnt/scratch/kiln-yocto/runs.log.
set -euo pipefail
KAS_IMAGE=ghcr.io/siemens/kas/kas@sha256:4b210b0be3c887875973c4f4c35470b4ecf3edd2346c9de1bdd33feae5b86e94 # kas 5.5
ROOT=/mnt/scratch/kiln-yocto
HERE=$(cd "$(dirname "$0")/.." && pwd)
NAME=${KILN_YOCTO_NAME:-kiln-yocto-build}
# The Kiln OS sources the recipes read (KILN_SRC=/kiln): a git archive of one
# commit of the Kiln tree, mounted read-only
KILN_TREE=${KILN_TREE:-$HOME/.cache/kiln-tmp/wt-n4m-merged}
KILN_COMMIT=${KILN_COMMIT:-41dcfdac1ef815b94ea23a27451ba37b0482efe1}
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
		echo "Kiln builder busy ($busy autobuild processes), waiting 5 min"; sleep 300
	done
}
wait_idle

rsync -a --delete --exclude 'scratch*/' "$HERE/" "unraid:$ROOT/src/"
if ! ssh unraid test -d "$ROOT/kiln-src/$KILN_COMMIT"; then
	git -C "$KILN_TREE" archive --format=tar "$KILN_COMMIT" |
		ssh unraid "mkdir -p $ROOT/kiln-src/$KILN_COMMIT.tmp && tar -x -C $ROOT/kiln-src/$KILN_COMMIT.tmp && mv $ROOT/kiln-src/$KILN_COMMIT.tmp $ROOT/kiln-src/$KILN_COMMIT"
fi

ssh unraid "docker ps -q -f name='^kiln-yocto-hashserv\$' | grep -q ." ||
	{ echo "tower-build: the hash server (container kiln-yocto-hashserv) is not running" >&2; exit 1; }

wait_idle
ssh unraid "bash -s -- $(printf '%q ' "$NAME" "$KAS_IMAGE" "$ROOT" "$KILN_COMMIT" "$NET" "$@")" <<'EOF'
set -uo pipefail
NAME=$1 IMG=$2 ROOT=$3 KC=$4 NET=$5; shift 5
mkdir -p "$ROOT/work" && chown 1000:100 "$ROOT/work"
start=$(date +%s)
echo "$(date -Is) START kiln=$KC net=$NET $*" >> "$ROOT/runs.log"
docker run --rm --name "$NAME" --user root --network "$NET" \
	-e KILN_COMMIT="$KC" -e USER_ID=1000 -e GROUP_ID=100 -e KAS_WORK_DIR=/scratch/work -e KAS_BUILD_DIR=/scratch/work/build \
	-v "$ROOT:/scratch" -v "$ROOT/src:/repo:ro" -v "$ROOT/kiln-src/$KC:/kiln:ro" -w /repo \
	--entrypoint nice "$IMG" -n 19 ionice -c3 /container-entrypoint "$@"
rc=$?
end=$(date +%s)
du=$(cd "$ROOT" && du -sh --apparent-size tmp sstate downloads hashserv work 2>/dev/null | tr '\t\n' '= ')
duz=$(cd "$ROOT" && du -sh tmp sstate downloads hashserv work 2>/dev/null | tr '\t\n' '= ')
echo "$(date -Is) END rc=$rc wall=$((end - start))s $* | apparent: $du | on disk: $duz" >> "$ROOT/runs.log"
tail -1 "$ROOT/runs.log"
exit $rc
EOF
