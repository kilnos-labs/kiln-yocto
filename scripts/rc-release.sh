#!/bin/bash
# A Kiln OS release, staged from the Yocto build the way Kiln's builder
# stages one (tools/autobuild.sh stage_release): Kiln's own
# tools/release.sh VERSION --public --no-build --neptune4max --dry-run
# [--pre], with --printer ID for each printer of scripts/printers.sh, unchanged, in a clean checkout of the pinned Kiln commit, on
# a Buildroot-shaped folder of links to the Yocto images; then the
# licences file and the source archives (scripts/legal-info.py, from OE's
# archiver: kas/legal-info.yml) and manifest.txt. Nothing is tagged,
# pushed or uploaded; the stage is published by Kiln's usual publish step.
# Runs inside the kas container (kas shell kas/MACHINE.yml:kas/release-rcN.yml -c ...) after
#   bitbake kiln-image-ad5x mc:ad5x-recovery:ad5x-bootloader  (kas/ad5x.yml)
#   bitbake kiln-neptune4max-emmc                             (kas/neptune4max.yml)
#   bitbake its image, or its card recipe   (kas/ID.yml, scripts/printers.sh)
# all with kas/legal-info.yml and the release's kas file, and
#   bitbake build-sysroots -c build_native_sysroot
#   rc-release.sh VERSION OUTDIR
# Env: KILN_COMMIT (40 hex, the pinned commit), GITHUB_REPO (manifest
# github=), BRANCH (manifest branch=, default master), RUN (manifest
# run=), LOGS (manifest logs=), BUILD_CONFIG (the builds' "Build
# Configuration" blocks, yocto-build.txt in the licences file),
# MANIFEST_LOGS (logs= as the publish host sees it, default LOGS), STOCK
# (stock firmware for the vendor-free check, below), SOURCES_KILN_YOCTO
# (1: this repository's archive in sources/ too), OLD_NAMES (below),
# KILN_PIN_BACK (repositories whose pin may go back, manifest pin_back=).
set -euo pipefail
V=$1
OUT=$2
T=/scratch/tmp/kiln
TR=/scratch/tmp/kiln-ad5x-recovery
TRN=/scratch/tmp/kiln-neptune4max-recovery
MIRROR=/scratch/kiln-mirror/kiln-os.git
HERE=$(dirname "$(realpath "$0")")
: "${KILN_COMMIT:?}" "${GITHUB_REPO:?}"
BRANCH=${BRANCH:-master}
RUN=${RUN:-yocto-$V}
LOGS=${LOGS:-$OUT.logs}
die() { echo "rc-release: $*" >&2; exit 1; }
[[ $KILN_COMMIT =~ ^[0-9a-f]{40}$ ]] || die "KILN_COMMIT must be 40 hex digits"

NS=$T/sysroots/x86_64
[ -x "$NS/usr/bin/python3-native/python3" ] && [ -x "$NS/usr/bin/unsquashfs" ] ||
	die "no native sysroot in $NS (bitbake build-sysroots -c build_native_sysroot)"
MAIN=$T/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo
RECD=$TR/deploy/images/ad5x/ad5x-recovery
N4M_OUT=$T/deploy/images/neptune4max/neptune4max-out
[ -f "$MAIN" ] && [ -f "$RECD/rootfs.squashfs" ] || die "no AD5X images (build kiln-image-ad5x first)"
[ -f "$N4M_OUT/neptune4max-system.squashfs" ] || die "no $N4M_OUT (build kiln-neptune4max-emmc first)"
. "$HERE/printers.sh"
for p in $(printer_ids); do
	printer "$p"
	[ -f "/scratch/tmp/$P_IMAGE" ] && { [ -z "$P_RIMAGE" ] || [ -f "/scratch/tmp/$P_RIMAGE" ]; } ||
		die "no $p images (build $P_RECIPE first)"
	[ -z "$P_CARD" ] || [ -f "/scratch/tmp/$P_OUT/$p-sdcard.img.xz" ] || die "no $p card image (build $P_CARD first)"
done

W=$(mktemp -d "${TMPDIR:-/tmp}/rc-release.XXXXXX")
trap 'rm -rf "$W"' EXIT
mkdir -p "$LOGS"
# A clean checkout of the pinned commit, with the tags (release.sh's PREV)
git -c safe.directory='*' clone -q --no-checkout "$MIRROR" "$W/kiln"
R=$W/kiln
git -C "$R" -c advice.detachedHead=false checkout -q "$KILN_COMMIT"
git -C "$R" switch -q -C "$BRANCH"	# release.sh names the branch in messages only
# The printers' own files at their pins (nothing while kiln-os pins none);
# release.sh checks the pins again in the clones
bash "$HERE/kiln-overlay.sh" "$R" /scratch/work || die "the printers' own files"
export KILN_PRINTER_REPOS=/scratch/work
echo "rc-release: Kiln $(git -C "$R" rev-parse --short=12 HEAD), previous release $(git -C "$R" describe --tags --abbrev=0 --match 'v[0-9]*')"

# Buildroot's output folders, as links to the Yocto images
mkdir -p "$R/buildroot/output/images" "$R/buildroot/output/host/bin" \
	"$R/buildroot/output-recovery/images" "$R/buildroot/output-neptune4max-image"
ln -s "$MAIN" "$R/buildroot/output/images/rootfs.squashfs"
ln -s "$RECD/rootfs.squashfs" "$R/buildroot/output-recovery/images/rootfs.squashfs"
ln -s "$RECD/bootloader" "$R/buildroot/output-recovery/images/bootloader"
# buildroot/output/host/bin/unsquashfs: check_vendor_free.sh hashes every
# file it unpacks with it, and release.sh reads one file (-cat). Kiln's
# builder runs as root; here, as a user, a file without owner read
# (usr/bin/sudo, 4111) stops the hashing, so the unpacked tree (-d DIR)
# gets owner read. Nothing that makes a release file unpacks through
# this path (make_swu.sh takes unsquashfs from PATH, below)
cat > "$R/buildroot/output/host/bin/unsquashfs" <<WRAP
#!/bin/sh
d= prev=
for a in "\$@"; do [ "\$prev" = -d ] && d=\$a; prev=\$a; done
"$NS/usr/bin/unsquashfs" "\$@" || exit \$?
[ -z "\$d" ] || [ "\$(id -u)" = 0 ] || chmod -R u+rX "\$d"
WRAP
chmod 0755 "$R/buildroot/output/host/bin/unsquashfs"
ln -s "$NS/usr/bin/mksquashfs" "$R/buildroot/output/host/bin/"
ln -s "$N4M_OUT" "$R/buildroot/output-neptune4max-image/out"
# legal NAME TMPDIR: where legal-info finds that build's sources and licences,
# release-job.sh's own copy (keep_legal), else the shared folder
legal() { local k=/scratch/work/release-$V/legal/$1; if [ -d "$k/deploy/sources" ]; then echo "$k"; else echo "$2"; fi; }
POPT=() PLEGAL=() CARDS=
for p in $(printer_ids); do
	printer "$p"
	mkdir -p "$R/buildroot/output-$p/images"
	case $P_IMAGE in *.ext4) f=rootfs.ext4 ;; *.tar) f=rootfs.tar ;; *) f=rootfs.squashfs ;; esac
	ln -s "/scratch/tmp/$P_IMAGE" "$R/buildroot/output-$p/images/$f"
	POPT+=(--printer "$p") PLEGAL+=("$p=$(legal "$p" "/scratch/tmp/${P_IMAGE%%/*}"):$p:$P_RECIPE${P_LEGAL:+:$P_LEGAL}")
	if [ -n "$P_CARD" ]; then	CARDS=1	# where the board's own build.sh puts them
		mkdir -p "$R/buildroot/output-$p-image"
		ln -s "/scratch/tmp/$P_OUT" "$R/buildroot/output-$p-image/out"
	fi
	[ -n "$P_RIMAGE" ] || continue
	mkdir -p "$R/buildroot/output-$p-recovery/images"
	ln -s "/scratch/tmp/$P_RIMAGE" "$R/buildroot/output-$p-recovery/images/rootfs.squashfs"
	PLEGAL+=("$p-recovery=$(legal "$p-recovery" "/scratch/tmp/${P_RIMAGE%%/*}"):$p:$P_RRECIPE")
done
# The stock firmware check_vendor_free.sh compares file hashes with, as on
# Kiln's builder (firmware/, git-ignored there): STOCK holds
# ff-repo/stock5x and stock-3.1.0/unpacked
if [ -n "${STOCK:-}" ]; then
	[ -d "$STOCK/ff-repo/stock5x" ] && [ -d "$STOCK/stock-3.1.0/unpacked" ] || die "STOCK: no $STOCK/ff-repo/stock5x or stock-3.1.0/unpacked"
	mkdir -p "$R/firmware/ff-repo" "$R/firmware/stock-3.1.0"
	ln -s "$STOCK/ff-repo/stock5x" "$R/firmware/ff-repo/stock5x"
	ln -s "$STOCK/stock-3.1.0/unpacked" "$R/firmware/stock-3.1.0/unpacked"
else
	echo "rc-release: no STOCK: the vendor-free check compares names and file types only"
fi

# Tools: as meta-ad5x's scripts/ad5x-release-files.sh (the native python3 with Pillow,
# Noto Sans from the build for make_install_screens.py)
mkdir -p "$W/bin"
ln -s "$NS/usr/bin/unsquashfs" "$NS/usr/bin/mksquashfs" "$W/bin/"
FONTS=$NS/usr/share/kiln-fonts-noto
[ -f "$FONTS/NotoSans-Regular.ttf" ] || die "no $FONTS"
cat > "$W/bin/python3" <<EOF
#!/bin/sh
case "\${1:-}" in
*/make_install_screens.py)
	exec "$NS/usr/bin/python3-native/python3" -c '
import runpy, sys
sys.path.insert(0, sys.argv[1].rsplit("/", 1)[0])
import make_logo
make_logo.FONTS = "$FONTS"
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "\$@" ;;
esac
exec "$NS/usr/bin/python3-native/python3" "\$@"
EOF
chmod 0755 "$W/bin/python3"
for t in zip unzip cpio openssl sha256sum tar xz zstd; do
	command -v $t > /dev/null && continue
	[ -x "$NS/usr/bin/$t" ] || die "$t: not in this container nor in $NS/usr/bin"
	ln -s "$NS/usr/bin/$t" "$W/bin/$t"
done
# Ext4 and card images (check_vendor_free.sh, release.sh): e2fsprogs and
# mtools; debugfs gives the unpacked tree owner read, as unsquashfs above
for t in debugfs mcopy mdir; do
	x=
	for d in "$NS/sbin" "$NS/usr/bin"; do [ ! -x "$d/$t" ] || x=$d/$t; done
	[ -n "$x" ] || x=$(command -v $t) || { [ -z "$CARDS" ] || die "$t: not in $NS"; continue; }
	[ $t = debugfs ] || { ln -s "$x" "$W/bin/$t"; continue; }
	cat > "$W/bin/debugfs" <<WRAP
#!/bin/sh
"$x" "\$@"; r=\$?
for a in "\$@"; do
	case \$a in "rdump / "*) [ "\$(id -u)" = 0 ] || chmod -R u+rX "\${a#rdump / }" ;; esac
done
exit \$r
WRAP
	chmod 0755 "$W/bin/debugfs"
done
export PATH=$W/bin:$PATH

# Kiln's release step, unchanged (stage_release's call). The old file names
# only in v1.3.1 and the stable releases before it, built again
# (printers.sh old_names, as staged-check.sh wants it); OLD_NAMES=yes or no
# overrides
if old_names "$V"; then OLD_NAMES=${OLD_NAMES:-yes}; else OLD_NAMES=${OLD_NAMES:-no}; fi
export KILN_RELEASE_OLD_NAMES=$OLD_NAMES
PRE=()
[ "$(cd "$R" && python3 tools/release_version.py pre "$V")" = true ] && PRE=(--pre)
(cd "$R" && git -c safe.directory='*' status --porcelain --untracked-files=no | head -3)
(cd "$R" && tools/release.sh "$V" --public --no-build --neptune4max --dry-run "${PRE[@]}" "${POPT[@]}") \
	> "$LOGS/release.log" 2>&1 || { tail -20 "$LOGS/release.log"; die "release.sh failed (log $LOGS/release.log)"; }
tail -12 "$LOGS/release.log"
DIST=$R/dist/$V
NAME=kiln-os-$V
# The file names' makers and models for the manifest (stage_release in
# Kiln's tools/autobuild.sh; docs/releasing.md "File names"): Kiln's
# device.toml [release] asset_prefix, which release.sh named the files by
PRE_AD=$(cd "$R" && python3 buildroot/board/common/kiln_device.py get buildroot/board/ad5x/device.toml asset_prefix) &&
	PRE_N4=$(cd "$R" && python3 buildroot/board/common/kiln_device.py get buildroot/board/neptune4max/device.toml asset_prefix) &&
	[ -n "$PRE_AD" ] && [ -n "$PRE_N4" ] || die "no [release] asset_prefix in a device.toml (Kiln before the new file names)"
for f in "$NAME-$PRE_AD-update.zip" "$NAME-$PRE_AD-update.swu" "$NAME-$PRE_N4-update.squashfs"; do
	[ -f "$DIST/$f" ] || die "release.sh made no $f"
done

# The licences file and the source archives (publish_sources.sh's part),
# with the container's python3: its downloads (GitHub) need its CA
# certificates, which the build's native python3 doesn't have
[ -s "${BUILD_CONFIG:-}" ] || die "no BUILD_CONFIG file"
L_=()
for l in bitbake openembedded-core meta-openembedded meta-swupdate; do L_+=(--layer "$l=/scratch/work/$l"); done
# The printers' repositories, GPL like this one: their layers are part of the
# images' source, as they were when they were folders here
pins=$(/usr/bin/python3 "$HERE/pins.py" --printers kas/printers.yml) || die "kas/printers.yml"
while read -r l _; do L_+=(--kiln-layer "$l=/scratch/work/$l"); done <<< "$pins"
# kiln-yocto itself (this repository): only with SOURCES_KILN_YOCTO=1;
# publishing it (and its licence) is the owner's decision
if [ "${SOURCES_KILN_YOCTO:-0}" = 1 ]; then
	L_+=(--layer "kiln-yocto=$(dirname "$HERE")")
else
	echo "rc-release: kiln-yocto's own source archive held back (SOURCES_KILN_YOCTO=1 adds it)"
fi
/usr/bin/python3 -I "$HERE/legal-info.py" --tag "$V" --out "$W/legal" \
	--repo "$GITHUB_REPO" --kiln "$R" --config "$BUILD_CONFIG" "${L_[@]}" \
	main="$(legal ad5x "$T"):ad5x:kiln-image-ad5x" \
	recovery="$(legal ad5x-recovery "$TR"):ad5x:kiln-image-ad5x-recovery:ad5x-bootloader" \
	neptune4max="$(legal neptune4max "$T"):neptune4max:kiln-image-neptune4max" \
	"${PLEGAL[@]}" \
	> "$LOGS/sources.log" 2>&1 || { tail -40 "$LOGS/sources.log"; die "legal-info.py failed (log $LOGS/sources.log)"; }
cp "$W/legal/legal-check.txt" "$LOGS/"
mv "$W/legal/$NAME-licenses.tar.gz" "$DIST/"
mv "$W/legal/sources" "$DIST/sources"
( cd "$DIST" && sha256sum "$NAME-licenses.tar.gz" >> SHA256SUMS )
( cd "$DIST/sources" && find . -maxdepth 1 -name 'src-*' -printf '%f\0' | sort -z |
	xargs -0 -r sha256sum > SHA256SUMS )
{
	echo "version=$V"
	echo "commit=$KILN_COMMIT"
	echo "branch=$BRANCH"
	echo "run=$RUN"
	echo "staged=$(date -Iseconds)"
	echo "prerelease=$(cd "$R" && python3 tools/release_version.py pre "$V")"
	echo "github=$GITHUB_REPO"
	echo "neptune4max=yes"
	echo "neptune4max_install=$(. "$R/buildroot/board/neptune4max/release.conf"; [ "${INSTALL_FILES:-no}" = yes ] && echo yes || echo no)"
	# The file names: kiln-os-VERSION-MAKER-MODEL-..., and the old-name
	# copies of the update files (release.sh OLD_NAMES), as stage_release
	echo "ad5x_prefix=$PRE_AD"
	echo "neptune4max_prefix=$PRE_N4"
	echo "old_names=$([ -f "$DIST/$NAME-update.zip" ] && echo yes || echo no)"
	# The other printers' files, a line each: device=ID FILE...
	[ ! -f "$DIST/devices/manifest" ] || cat "$DIST/devices/manifest"
	# The publish checks the pins again: the same ones may go back there
	[ -z "${KILN_PIN_BACK:-}" ] || echo "pin_back=$KILN_PIN_BACK"
	echo "logs=${MANIFEST_LOGS:-$LOGS}"
} > "$DIST/manifest.txt"
rm -rf "$OUT" && mkdir -p "$(dirname "$OUT")" && mv "$DIST" "$OUT"
echo "rc-release: staged $V in $OUT"
(cd "$OUT" && ls -l && cat manifest.txt && sha256sum -c --quiet SHA256SUMS && echo "SHA256SUMS ok" &&
	(cd sources && sha256sum -c --quiet SHA256SUMS) && echo "sources/SHA256SUMS ok")
