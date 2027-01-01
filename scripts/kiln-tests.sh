#!/bin/bash
# Kiln's tests for a build, in kiln-testbuild (bwrap, qemu-user, HelixScreen's
# build tools), in two phases (scripts/kiln-steps.sh):
#   kiln-tests.sh gate ROUND     the source-only steps, before a build
#   kiln-tests.sh images ROUND   the steps that need the built images
# ROUND: a round's folder set up by scripts/release.sh: kiln-os/ (the tested
# commit), printers/ (the repositories it pins), scripts/ (this folder), smoke-lib/, bitbake-lib/, firmware/ (stock
# references); images: t/, tr/, n4m/ and dl/. Logs in ROUND/logs/PHASE,
# ending with done (its exit code).
set -uo pipefail
PHASE=${1:?gate or images} B=$(realpath "${2:?ROUND}")
SCRIPTS=$B/scripts
LOGD=$B/logs/$PHASE
die() { echo "kiln-tests: $*" >&2; mkdir -p "$LOGD"; echo 2 > "$LOGD/done"; exit 2; }
case $PHASE in gate|images) ;; *) die "gate or images, not $PHASE" ;; esac
# Exited orphans are reaped, and SIGPIPE is the default one (reaper.py)
[ -n "${KILN_TESTS_REAPED:-}" ] || KILN_TESTS_REAPED=1 exec python3 -I "$SCRIPTS/reaper.py" bash "$0" "$@"
[ -n "${KEEP:-}" ] || rm -rf "${LOGD:?}"	# KEEP: a repeat of single steps (kiln-steps.sh)
mkdir -p "$LOGD"
trap 'r_=$?; [ -f "$LOGD/done" ] || echo "$r_" > "$LOGD/done"' EXIT
for t in bwrap hexdump setpriv patch curl ssh unshare unsquashfs qemu-mipsel-static qemu-aarch64-static; do
	command -v "$t" > /dev/null || die "no $t in this container (Kiln's tools/builder/Dockerfile)"
done
b=$(grep -l mipsel /proc/sys/fs/binfmt_misc/* 2>/dev/null | head -1)
[ -n "$b" ] && grep -q '^flags:.*F' "$b" || die "no binfmt_misc qemu-mipsel entry with flag F (tools/builder/binfmt.sh)"
# Some tests run as nobody: a folder that user can read and write
# (a short name: Unix sockets allow about 100 characters, and Kiln shortens
# some messages the tests read). One round at a time, so emptied here
export TMPDIR=/work/t/$PHASE
rm -rf "${TMPDIR:?}"; mkdir -p "$TMPDIR"; chmod 0755 "$B" /work/t; chmod 1777 "$TMPDIR"
export PROGRESS=${PROGRESS:-$B/progress.json} ROUND=${ROUND:-$(basename "$B")} SCRIPTS PHASE
SUMMARY=$LOGD/summary.txt
[ -n "${KEEP:-}" ] || : > "$SUMMARY"
# Kiln's own release tools look for the clones here
[ -z "$(ls -A "$B/printers" 2>/dev/null)" ] || export KILN_PRINTER_REPOS=$B/printers
export KILN_SMOKE_LIB=$B/smoke-lib BITBAKE_LIB=$B/bitbake-lib
if [ "$PHASE" = images ]; then
	T=$B/t TR=$B/tr KILN=$B/kiln-os PRINTERS=$B/printers DL=$B/dl FIRMWARE=$B/firmware N4M=$B/n4m/neptune4max-system.squashfs \
		STEPS=kiln-list nice -n 10 bash "$SCRIPTS/ad5x-test.sh" "$LOGD"
	r=$?
	echo "$r" > "$LOGD/done"
	exit "$r"
fi

# The gate's Kiln tree: the tested commit with the patched Klipper and
# Moonraker sources where Kiln's build leaves them, no images
W=$(mktemp -d "$TMPDIR/gate.XXXXXX")
trap 'r_=$?; rm -rf "$W"; [ -f "$LOGD/done" ] || echo "$r_" > "$LOGD/done"' EXIT
chmod 0755 "$W"
R=$W/kiln
git -c safe.directory='*' clone -q --shared --no-checkout "$B/kiln-os" "$R" &&
	git -C "$R" -c advice.detachedHead=false checkout -q "$(git -c safe.directory='*' -C "$B/kiln-os" rev-parse HEAD)" || die "can't copy kiln-os"
bash "$SCRIPTS/kiln-overlay.sh" "$R" "$B/printers" || die "the printers' own files"
CACHE=${KILN_DL_CACHE:-$(dirname "$B")/dl-cache}
mkdir -p "$CACHE"
source_tree() {	# PKG REPO: the pinned source with Kiln's shared patches
	local pkg=$1 v want f p
	v=$(sed -n "s/^${pkg^^}_VERSION[[:space:]]*=[[:space:]]*//p" "$R/buildroot/package/$pkg/$pkg.mk")
	f=$pkg-$v.tar.gz
	want=$(awk -v f="$f" '$1 == "sha256" && $3 == f { print $2 }' "$R/buildroot/package/$pkg/$pkg.hash")
	[ -n "$v" ] && [ -n "$want" ] || die "no pin or checksum for $pkg"
	if [ "$(sha256sum < "$CACHE/$f" 2>/dev/null | cut -d' ' -f1)" != "$want" ]; then
		curl -sSfL --retry 3 -o "$CACHE/$f.new" "https://github.com/$2/archive/$v.tar.gz" || die "can't fetch $pkg $v"
		[ "$(sha256sum < "$CACHE/$f.new" | cut -d' ' -f1)" = "$want" ] || die "$pkg $v: wrong checksum"
		mv "$CACHE/$f.new" "$CACHE/$f"
	fi
	mkdir -p "$R/buildroot/dl/$pkg" "$R/buildroot/output/build/$pkg-$v"
	ln -s "$CACHE/$f" "$R/buildroot/dl/$pkg/$f"
	tar -xzf "$CACHE/$f" --strip-components=1 -C "$R/buildroot/output/build/$pkg-$v"
	for p in "$R/buildroot/patches/shared/$pkg"/*.patch; do
		patch -s -p1 -d "$R/buildroot/output/build/$pkg-$v" < "$p" > "$LOGD/patch-$pkg.log" 2>&1 ||
			{ cat "$LOGD/patch-$pkg.log" >&2; die "$(basename "$p") does not apply to $pkg $v"; }
	done
	echo "$pkg $v: $(ls "$R/buildroot/patches/shared/$pkg"/*.patch | wc -l) patches applied"
}
source_tree klipper Klipper3d/klipper
source_tree moonraker Arksine/moonraker
# The other sources tests read (mbedTLS, pyserial, display_connector, the
# web interfaces): the test builder's download folder, as links
for d in "${KILN_DL:-/work/repo/buildroot/dl}"/*; do
	[ -e "$R/buildroot/dl/${d##*/}" ] || ln -s "$d" "$R/buildroot/dl/"
done
mkdir -p "$R/firmware/builds"
[ ! -d "$B/firmware/builds" ] || cp -a "$B/firmware/builds/." "$R/firmware/builds/"
for d in ff-repo stock-3.1.0; do [ ! -d "$B/firmware/$d" ] || ln -s "$B/firmware/$d" "$R/firmware/$d"; done
chown -R nobody: "$R/firmware/builds"
# shellcheck source=scripts/kiln-steps.sh
. "$SCRIPTS/kiln-steps.sh"
echo "$rc" > "$LOGD/done"
exit "$rc"
