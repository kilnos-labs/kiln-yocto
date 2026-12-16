#!/bin/bash
# The Neptune 4 Max's release files from the Yocto build's image/assemble.sh
# output, by the same steps and checks as Kiln's tools/release.sh
# --neptune4max [--neptune4max-install] (its lines on N4M_SQ, N4M_EMMC,
# N4M_MCU), so the Yocto output is checked the way a release checks
# Buildroot's:
#   kiln-os-VERSION-neptune4max-update.squashfs   (always)
#   kiln-os-VERSION-neptune4max-install.img.xz    (INSTALL=1)
#   kiln-os-VERSION-neptune4max-install-kit.zip   (INSTALL=1)
# Runs inside the kas container (scripts/tower-build.sh shell ...).
#   n4m-release-files.sh [OUT [DIST]]
set -euo pipefail
T=/scratch/tmp/kiln
export PATH=$T/sysroots/x86_64/usr/bin:$T/sysroots/x86_64/usr/sbin:$T/sysroots/x86_64/bin:$PATH
OUT=${1:-$T/deploy/images/neptune4max/neptune4max-out}
DIST=${2:-/scratch/work/n4m-release}
KILN=/scratch/work/kiln-os
die() { echo "n4m-release-files: $*" >&2; exit 1; }

N4M_SQ=$OUT/neptune4max-system.squashfs
[ -f "$N4M_SQ" ] && [ -f "$OUT/kiln-version" ] && [ -f "$OUT/SHA256SUMS" ] || die "no $N4M_SQ, kiln-version or SHA256SUMS"
VERSION=$(sed -n 's/^VERSION=//p' "$OUT/kiln-version")
[ -n "$VERSION" ] || die "$OUT/kiln-version has no VERSION"
NAME=kiln-os-$VERSION
[ "$(grep -cE '  (neptune4max-system\.squashfs|kiln-version)$' "$OUT/SHA256SUMS")" = 2 ] &&
	( cd "$OUT" && grep -E '  (neptune4max-system\.squashfs|kiln-version)$' SHA256SUMS | sha256sum -c --quiet ) ||
	die "$N4M_SQ or its kiln-version doesn't match $OUT/SHA256SUMS"
bash $KILN/tools/check_vendor_free.sh --no-stock -q "$N4M_SQ" || die "vendor files in the system image"
rm -rf "$DIST" && mkdir -p "$DIST"
cp "$N4M_SQ" "$DIST/$NAME-neptune4max-update.squashfs"
echo "update: $DIST/$NAME-neptune4max-update.squashfs"

[ "${INSTALL:-0}" = 1 ] || exit 0
N4M_EMMC=$OUT/neptune4max-emmc.img.zst
N4M_MCU=$OUT/mcu-firmware
command -v xz > /dev/null && command -v zstd > /dev/null || die "needs xz and zstd"
n4mfiles='neptune4max-emmc\.img\.zst|mcu-firmware/(elegoo_k1\.bin|X_4\.bin|README\.txt|VERSION)'
[ "$(grep -cE "  ($n4mfiles)\$" "$OUT/SHA256SUMS")" = 5 ] &&
	( cd "$OUT" && grep -E "  ($n4mfiles)\$" SHA256SUMS | sha256sum -c --quiet ) ||
	die "the eMMC image or the mainboard firmware doesn't match $OUT/SHA256SUMS"
N4M_RAW=$(sed -n 's/^# raw size of neptune4max-emmc.img: \([0-9]*\) bytes, sha256 \([0-9a-f]\{64\}\)$/\1 \2/p' "$OUT/SHA256SUMS")
[ -n "$N4M_RAW" ] || die "SHA256SUMS doesn't name the raw image's size and sha256"
[ "$(zstd -dc "$N4M_EMMC" | sha256sum | cut -d' ' -f1)" = "${N4M_RAW#* }" ] ||
	die "$N4M_EMMC doesn't unpack to the image its build listed"
zstd -dc "$N4M_EMMC" | nice -n 19 xz -T12 -6 > "$DIST/$NAME-neptune4max-install.img.xz"
[ "$(xz -dc "$DIST/$NAME-neptune4max-install.img.xz" | sha256sum | cut -d' ' -f1)" = "${N4M_RAW#* }" ] ||
	die "the .xz doesn't unpack to the same image"
bash $KILN/tools/make_neptune4max_kit.sh -m "$N4M_MCU" -V "$VERSION" \
	-o "$DIST/$NAME-neptune4max-install-kit.zip" > /dev/null || die "make_neptune4max_kit.sh failed"
# reproducible: the Kiln commit's time, sorted entries (release-normalize.py)
EPOCH=${SOURCE_DATE_EPOCH:-$(git -c safe.directory='*' -C "$KILN" log -1 --format=%ct)}
python3 -I "$(dirname "$(realpath "$0")")/release-normalize.py" "$EPOCH" \
	"$DIST/$NAME-neptune4max-install-kit.zip" || die "release-normalize.py failed"
bash $KILN/tools/check_vendor_free.sh --no-stock -q "$DIST/$NAME-neptune4max-install-kit.zip" ||
	die "vendor files in the install kit"
ls -l "$DIST"
