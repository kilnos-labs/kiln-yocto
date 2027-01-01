#!/bin/bash
# Does this kiln-yocto still build a published release's images? Builds all of
# its images again as a trial (scripts/release.sh --trial: every test, no
# printer, nothing published) and compares them with the published stage,
# byte for byte (scripts/same-release.py).
#   KILN_TREE=~/kiln-os scripts/prove-same.sh VERSION [--check]
# --check: only the guards; nothing is started or changed.
# It asks nothing and stops at the first thing it doesn't expect. The
# published stage is only read; it is checked before and after. The folder
# with the published round's job logs is set aside and put back at the end;
# the trial's own stay in work/release-VERSION-proof and staged/trial-VERSION.
# The image recipes are cleaned first: with unchanged signatures BitBake
# would otherwise hand out the published build's images again.
# Needs what release.sh needs: the build machine as ssh host "unraid",
# KILN_TREE with the release's commit on the branch its kas file names.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); cd "$HERE"
V=${1:?VERSION} CHECK=
case ${2:-} in '') ;; --check) CHECK=1 ;; *) echo "prove-same: $2?" >&2; exit 2 ;; esac
say() { echo "$(date '+%H:%M:%S') prove-same: $*"; }
stop() { say "STOPPED: $*" >&2; exit 1; }
rsh() { ssh -n unraid "$@"; }
Y=/mnt/scratch/kiln-yocto
KAS=kas/release-$V.yml
. scripts/printers.sh
# What is built again: MACHINE RECIPE... (a card's recipe with its image)
IMAGES="
ad5x kiln-image-ad5x mc:ad5x-recovery:kiln-image-ad5x-recovery
neptune4max kiln-neptune4max-emmc kiln-image-neptune4max mc:neptune4max-recovery:kiln-image-neptune4max-recovery
creator5 kiln-image-creator5 mc:creator5-recovery:kiln-image-creator5-recovery
snapmakeru1 kiln-image-snapmakeru1 kiln-initramfs-snapmakeru1 kiln-boot-snapmakeru1
flsunt1 kiln-flsunt1-card kiln-image-flsunt1
flsunv400 kiln-flsunv400-card kiln-image-flsunv400
ad5m kiln-image-ad5m
"

# --- guards: read only
[[ $V =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.?[0-9]+)?$ ]] || stop "bad version $V"
git ls-files --error-unmatch "$KAS" > /dev/null 2>&1 || stop "$KAS is not in git: not a release of this repository"
[ -z "$(git status --porcelain)" ] || stop "this checkout has changes: commit them, a stage archives commits"
for m in ad5x neptune4max $(printer_ids); do
	awk -v m="$m" '$1 == m { f = 1 } END { exit !f }' <<< "$IMAGES" || stop "no image recipes of $m listed in this script"
done
read -r _ _ REF COMMIT <<< "$(scripts/pins.py "kas/ad5x.yml:$KAS" | grep '^kiln-os ')"
[[ $COMMIT =~ ^[0-9a-f]{40}$ ]] || stop "no kiln-os commit in $KAS"
: "${KILN_TREE:?the local Kiln tree}"
git -C "$KILN_TREE" merge-base --is-ancestor "$COMMIT" "refs/heads/$REF" 2> /dev/null ||
	stop "$KILN_TREE has no branch $REF with ${COMMIT:0:12} on it"
rsh true || stop "no ssh to the build machine"
rsh "[ -f $Y/staged/$V/manifest.txt ]" || stop "no published stage $Y/staged/$V"
[ "$(rsh "sed -n 's/^commit=//p' $Y/staged/$V/manifest.txt")" = "$COMMIT" ] || stop "the published stage is not of ${COMMIT:0:12}"
rsh "[ -d $Y/work/release-$V ]" || stop "no $Y/work/release-$V (an earlier run that was cut off? then release-$V-published is it: move it back)"
for d in "staged/trial-$V" "staged/trial-$V.logs" "work/release-$V-published" "work/release-$V-proof"; do
	rsh "[ ! -e $Y/$d ]" || stop "$Y/$d is there already: an earlier proof? move it away first"
done
# Kiln's release.sh refuses a version that is tagged; the mirror gets its tags
# with later commits
[ -z "$(rsh "git -c safe.directory='*' --git-dir=$Y/kiln-mirror/kiln-os.git tag -l $V")" ] ||
	stop "the build machine's kiln-os mirror has the tag $V: the stage step would refuse the version"
free=$(rsh "df -BG --output=avail $Y | tail -1 | tr -dc 0-9")
need=$(rsh "du -sBG --total $Y/staged/$V $Y/work/release-$V | tail -1 | tr -dc '0-9\n' | head -1")
# the copies of this round, the images in the test container and the build's own
[ "$free" -ge $((4 * need)) ] || stop "$free GB free on the build machine, wants $((4 * need)) (4 times the published stage and its logs)"
rsh "docker ps -q -f name='^kiln-testbuild\$' | grep -q . && docker ps -q -f name='^kiln-yocto-hashserv\$' | grep -q ." ||
	stop "kiln-testbuild or kiln-yocto-hashserv is not running"
rsh "! docker ps --format '{{.Names}}' | grep -qx -e kiln-yocto-build -e kiln-yocto-qemu" || stop "another build is running"
state() { rsh "cd $Y/staged/$V && find . -printf '%p %s %T@ %m\n' | LC_ALL=C sort | sha256sum"; }
before=$(state) && [ -n "$before" ] || stop "can't list the published stage"
say "the published stage's checksums"
rsh "cd $Y/staged/$V && sha256sum -c --quiet SHA256SUMS && cd sources && sha256sum -c --quiet SHA256SUMS" || stop "the published stage is not as its SHA256SUMS says"
say "$V, kiln-os ${COMMIT:0:12}, kiln-yocto $(git rev-parse --short=12 HEAD): guards passed, $free GB free"
[ -z "$CHECK" ] || exit 0

# --- the trial
T=$(mktemp -d)
restore() {
	local r=$?
	rm -rf "$T"
	# the trial's logs beside, the published round's back in their place
	rsh "cd $Y/work && [ -d release-$V-published ] && { [ ! -e release-$V ] || mv -n release-$V release-$V-proof; } &&
		[ ! -e release-$V ] && mv -n release-$V-published release-$V" || { say "PUT BACK BY HAND: $Y/work/release-$V-published to release-$V" >&2; r=1; }
	[ "$(state)" = "$before" ] || { say "THE PUBLISHED STAGE CHANGED: $Y/staged/$V" >&2; r=1; }
	exit "$r"
}
# The release's tag is not in this copy: release.sh takes no tagged version
git clone -q --no-checkout "$KILN_TREE" "$T/kiln" || stop "can't copy $KILN_TREE"
git -C "$T/kiln" update-ref "refs/heads/$REF" "$(git -C "$KILN_TREE" rev-parse "refs/heads/$REF")"
git -C "$T/kiln" tag -l "$V" | while read -r t; do git -C "$T/kiln" tag -d "$t" > /dev/null; done
export KILN_TREE=$T/kiln KILN_REF=$REF
trap restore EXIT
trap 'exit 130' INT TERM
rsh "mv -n $Y/work/release-$V $Y/work/release-$V-published && [ ! -e $Y/work/release-$V ]" || stop "can't set the published round's logs aside"
while read -r m recipes; do
	[ -n "$m" ] || continue
	say "clean: $m"
	scripts/tower-build.sh shell "kas/$m.yml:$KAS" -c "bitbake -c cleansstate $recipes" < /dev/null > "$T/clean.log" 2>&1 ||
		{ tail -20 "$T/clean.log" >&2; stop "cleaning $m's images"; }
done <<< "$IMAGES"
scripts/release.sh "$V" "$COMMIT" --trial || stop "the trial (its logs: ~/.cache/kiln-release)"
say "compare"
img=$(sed -n 's/^KAS_IMAGE=\([^ ]*\).*/\1/p' scripts/tower-build.sh)
rsh "docker run --rm --network none -v $Y:/y:ro --entrypoint python3 $img -I /y/src/scripts/same-release.py /y/staged/$V /y/staged/trial-$V" ||
	stop "the images are not the same"
[ "$(state)" = "$before" ] || stop "the published stage changed meanwhile"
say "PASS: $V's images are the published ones"
