#!/bin/bash
# The AD5X's release files from the Yocto build, by Kiln's own tools and the
# same steps and checks as tools/release.sh --public (its "Artifacts" part),
# under the same names (docs/releasing.md "File names": MAKER-MODEL is the
# AD5X's device.toml [release] asset_prefix, flashforge-ad5x):
#   kiln-os-VERSION-flashforge-ad5x-update.swu   the update (make_swu.sh -K --both)
#   kiln-os-VERSION-flashforge-ad5x-update.zip   the same as a zip
#   kiln-os-VERSION-flashforge-ad5x-install.zip  the install stick (make_install_stick.sh)
#   kiln-os-VERSION-flashforge-ad5x-rescue.zip   the eMMC rescue kit (make_rescue_kit.sh)
#   kiln-os-VERSION-update.swu, kiln-os-VERSION-update.zip
#                                 the update files under their old names too,
#                                 the same bytes (a stable release only;
#                                 OLD_NAMES=yes or no here overrides)
# A Kiln tree from before the new names (no asset_prefix) gets the old
# names only, as its release.sh made them.
# Unsigned, vendor-free (check_vendor_free.sh on both images and the kit).
# Signing (make_swu.sh --sign) stays on the laptop, outside this script.
# Runs inside the kas container (kas shell kas/MACHINE.yml -c ...), after
# bitbake kiln-image-ad5x (which builds mc:ad5x-recovery first).
#   ad5x-release-files.sh [DIST]
# Env: VERSION (default: the image's /etc/kiln-version), KILN (Kiln tree,
# default /scratch/work/kiln-os), T / TR (the main and recovery TMPDIRs).
set -euo pipefail
T=${T:-/scratch/tmp/kiln}
TR=${TR:-/scratch/tmp/kiln-ad5x-recovery}
KILN=${KILN:-/scratch/work/kiln-os}
DIST=${1:-/scratch/work/ad5x-release}
die() { echo "ad5x-release-files: $*" >&2; exit 1; }

# The build's own tools first: unsquashfs with LZO, python3 with Pillow
# (after the image build: bitbake build-sysroots -c build_native_sysroot,
# which puts every native recipe built so far into $T/sysroots/x86_64)
NS=$T/sysroots/x86_64
[ -x "$NS/usr/bin/python3-native/python3" ] && [ -x "$NS/usr/bin/unsquashfs" ] ||
	die "no native sysroot in $NS (bitbake build-sysroots -c build_native_sysroot)"
"$NS/usr/bin/python3-native/python3" -c 'from PIL import ImageFont, _imagingft' 2>/dev/null ||
	die "no Pillow with FreeType in $NS (python3-pillow-native; build-sysroots again)"
MAIN=$T/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo
RECD=$TR/deploy/images/ad5x/ad5x-recovery
REC=$RECD/rootfs.squashfs
BLDIST=$RECD/bootloader
[ -f "$MAIN" ] && [ -f "$REC" ] || die "missing $MAIN or $REC (build kiln-image-ad5x first)"

# A scratch view of the Kiln tree (links to every file): Kiln's tools find
# their own repository from $0 and are run unchanged. Nothing in KILN changes
W=$(mktemp -d "${TMPDIR:-/tmp}/ad5x-release.XXXXXX")
trap 'rm -rf "$W"' EXIT
cp -as "$(realpath "$KILN")" "$W/kiln"
R=$W/kiln
mkdir -p "$W/bin" "$R/buildroot/output/host/bin"
ln -s "$NS/usr/bin/unsquashfs" "$NS/usr/bin/mksquashfs" "$W/bin/"
ln -s "$NS/usr/bin/unsquashfs" "$R/buildroot/output/host/bin/unsquashfs"
# python3 for Kiln's tools: the native one (Pillow); make_install_screens.py
# draws with Noto Sans from the build's kiln-fonts-noto-native, not from this
# machine's /usr/share/fonts (make_logo.FONTS)
FONTS=$NS/usr/share/kiln-fonts-noto
[ -f "$FONTS/NotoSans-Regular.ttf" ] || die "no $FONTS (kiln-fonts-noto-native not in the native sysroot)"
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
# Tools Kiln's make_swu.sh, make_install_stick.sh, make_rescue_kit.sh and
# check_vendor_free.sh run: the kas container (kas 5.5) has all but zip,
# which the native sysroot has (zip-native). Any other one missing here is
# taken from the native sysroot the same way. sfdisk/mkfs.vfat are only for
# make_install_stick.sh --device, which this script doesn't use
for t in zip unzip cpio openssl sha256sum tar; do
	command -v $t > /dev/null && continue
	[ -x "$NS/usr/bin/$t" ] || die "$t: not in this container nor in $NS/usr/bin"
	ln -s "$NS/usr/bin/$t" "$W/bin/$t"
done
export PATH=$W/bin:$PATH

# release.sh's checks: versions, the slot, the recovery the main OS carries,
# vendor-free images, the boot loader's USB files
VERSION=${VERSION:-$(unsquashfs -cat "$MAIN" etc/kiln-version | sed -n 's/^VERSION=//p')}
[ -n "$VERSION" ] || die "no VERSION in the image's /etc/kiln-version"
NAME=kiln-os-$VERSION
# The old names: a stable release only (docs/releasing.md "File names")
case $VERSION in *-rc*) OLD_NAMES=${OLD_NAMES:-no} ;; *) OLD_NAMES=${OLD_NAMES:-yes} ;; esac
case $OLD_NAMES in yes|no) ;; *) die "OLD_NAMES: yes or no (got $OLD_NAMES)" ;; esac
# The files' maker and model (release.sh's prefix()); none in a Kiln tree
# from before the new names: the old names, no copies
AD=$NAME
if grep -q '^asset_prefix' "$R/buildroot/board/ad5x/device.toml" 2>/dev/null; then
	PRE=$(cd "$R" && python3 buildroot/board/common/kiln_device.py get buildroot/board/ad5x/device.toml asset_prefix) &&
		[ -n "$PRE" ] || die "no [release] asset_prefix in buildroot/board/ad5x/device.toml"
	AD=$NAME-$PRE
else
	OLD_NAMES=no
fi
for f in "$MAIN" "$REC"; do
	[ "$(stat -c %s "$f")" -le 104857600 ] || die "$f is larger than the 100 MiB slot"
done
inmain=$(unsquashfs -cat "$MAIN" usr/share/ad5x/recovery/rootfs.sha256 2>/dev/null || true)
[ "$inmain" = "$(sha256sum < "$REC" | cut -d' ' -f1)" ] ||
	die "the main image doesn't carry $REC (rebuild kiln-image-ad5x after the recovery)"
(cd "$R" && tools/check_vendor_free.sh "$MAIN") || die "main image contains Flashforge files"
(cd "$R" && tools/check_vendor_free.sh "$REC") || die "recovery image contains Flashforge files"
for f in spl-usb2.bin u-boot.bin; do
	[ -f "$BLDIST/$f" ] || die "$BLDIST/$f missing (ad5x-bootloader's deploy); the rescue kit needs it"
done

# Reproducible archives: Kiln's tools stamp the zips and the .swu with the
# time of the run (and a folder's read order); release-normalize.py puts
# the Kiln commit's time and a sorted order in their place, nothing else
# (the squashfs images are already bit-identical). The update zip before
# make_install_stick.sh copies it into the install zip
EPOCH=${SOURCE_DATE_EPOCH:-$(git -c safe.directory='*' -C "$KILN" log -1 --format=%ct 2>/dev/null)}
[ -n "$EPOCH" ] || die "no SOURCE_DATE_EPOCH and no git commit time in $KILN"
NORM="$NS/usr/bin/python3-native/python3 -I $(dirname "$(realpath "$0")")/release-normalize.py $EPOCH"

# The artifacts, as release.sh --public makes them
rm -rf "$DIST" && mkdir -p "$DIST"
DIST=$(realpath "$DIST")
cd "$R"
tools/make_swu.sh -r "$MAIN" -K -V "$VERSION" --both -o "$DIST/$AD-update.swu" > /dev/null
[ -f "$DIST/$AD-update.zip" ] || die "make_swu.sh wrote no zip"
$NORM "$DIST/$AD-update.swu" "$DIST/$AD-update.zip" || die "release-normalize.py failed"
tools/make_install_stick.sh -r "$REC" -m "$DIST/$AD-update.zip" -V "$VERSION" \
	-o "$DIST/install" --zip "$DIST/$AD-install.zip" \
	> "$DIST/install-stick.log" 2>&1 || die "make_install_stick.sh failed, see $DIST/install-stick.log"
rm -rf "$DIST/install"
$NORM "$DIST/$AD-install.zip" || die "release-normalize.py failed"
tools/make_rescue_kit.sh -b "$BLDIST" -V "$VERSION" -o "$DIST/$AD-rescue.zip" > /dev/null ||
	die "make_rescue_kit.sh failed"
$NORM "$DIST/$AD-rescue.zip" || die "release-normalize.py failed"
tools/check_vendor_free.sh -q "$DIST/$AD-rescue.zip" || die "the rescue kit contains Flashforge files"
# The update files under their old names (release.sh OLD_NAMES): copies
if [ "$OLD_NAMES" = yes ]; then
	cp "$DIST/$AD-update.zip" "$DIST/$NAME-update.zip"
	cp "$DIST/$AD-update.swu" "$DIST/$NAME-update.swu"
fi
(cd "$DIST" && sha256sum "$NAME"-* > SHA256SUMS)
ls -l "$DIST"
