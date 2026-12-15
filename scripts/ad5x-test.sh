#!/bin/bash
# Kiln's own AD5X image tests, unchanged, against the Yocto build's images:
# the image-based steps of tools/autobuild.sh test_all, in a copy of the
# Kiln tree whose buildroot/output{,-recovery} hold the Yocto files under
# Buildroot's names (images/rootfs.squashfs, images/rootfs.tar, target/).
#   ad5x-test.sh [LOGDIR]
# Env: KILN (Kiln tree at the commit the images were built from, default
# /scratch/work/kiln-os), T / TR (main and recovery TMPDIRs), STEPS (a
# subset, names as below).
# Needs, as Kiln's builder: bwrap, and a binfmt_misc qemu-mipsel entry
# with flag F (tools/qemu_stock.sh, tools/builder/binfmt.sh); exit 2 when
# missing. Runs no printer; touches nothing outside LOGDIR and its own
# temporary folder. The stock-firmware steps (install, restore-stock, ...)
# need Kiln's git-ignored firmware/ and are not run here, as on a builder
# without it.
set -uo pipefail
T=${T:-/scratch/tmp/kiln}
TR=${TR:-/scratch/tmp/kiln-ad5x-recovery}
KILN=${KILN:-/scratch/work/kiln-os}
LOGD=$(realpath -m "${1:-/scratch/work/ad5x-test}")
STEPS=${STEPS:-image moonraker moonraker-py wizard mcu recovery root-password-images}
die() { echo "ad5x-test: $*" >&2; exit "${2:-1}"; }

MAIN=$T/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo
MAINTAR=$T/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.tar
RECD=$TR/deploy/images/ad5x/ad5x-recovery
for f in "$MAIN" "$MAINTAR" "$RECD/rootfs.squashfs" "$RECD/rootfs.tar"; do
	[ -f "$f" ] || die "missing $f (build kiln-image-ad5x first)"
done
command -v bwrap > /dev/null || die "bwrap not installed (Kiln's qemu-user tests need it)" 2
b=$(grep -l mipsel /proc/sys/fs/binfmt_misc/* 2>/dev/null | head -1)
[ -n "$b" ] && grep -q '^flags:.*F' "$b" ||
	die "no binfmt_misc qemu-mipsel entry with flag F (tools/builder/binfmt.sh)" 2

# The Kiln tree as a separate copy (tests write logs and caches into it)
W=$(mktemp -d "${TMPDIR:-/tmp}/ad5x-test.XXXXXX")
trap 'rm -rf "$W"' EXIT
R=$W/kiln
if [ -d "$KILN/.git" ]; then
	git clone -q --shared --no-checkout "$KILN" "$R" &&
		git -C "$R" checkout -q "$(git -C "$KILN" rev-parse HEAD)" || die "can't copy $KILN"
else
	cp -a "$KILN" "$R" || die "can't copy $KILN"
fi
O=$R/buildroot/output OR=$R/buildroot/output-recovery
mkdir -p "$O/images" "$OR" "$O/target" "$OR/target"
ln -s "$MAIN" "$O/images/rootfs.squashfs"
ln -s "$MAINTAR" "$O/images/rootfs.tar"
ln -s "$RECD" "$OR/images"
# target/ as Buildroot leaves it (no device nodes: rootfs.tar has none either)
tar -xf "$MAINTAR" -C "$O/target" --no-same-owner --exclude='./dev/*' || die "can't unpack $MAINTAR"
tar -xf "$RECD/rootfs.tar" -C "$OR/target" --no-same-owner --exclude='./dev/*' || die "can't unpack the recovery tar"
# The Moonraker source its Python tests read (buildroot/output/build/
# moonraker-*): the Yocto recipe's (moonraker is in RM_WORK_EXCLUDE)
m=$(find "$T/work" -maxdepth 6 -path '*/moonraker/*' -name moonraker -type d \
	-exec test -f '{}/server.py' ';' -print 2>/dev/null | head -1)
[ -n "$m" ] && mkdir -p "$O/build" && ln -s "$(dirname "$m")" "$O/build/moonraker-yocto"
# unsquashfs for make_swu.sh: the build's (LZO)
NS=$T/sysroots/x86_64/usr/sbin
[ -x "$NS/unsquashfs" ] && mkdir -p "$O/host/bin" && ln -s "$NS/unsquashfs" "$O/host/bin/unsquashfs"

mkdir -p "$LOGD"
SUMMARY=$LOGD/summary.txt
: > "$SUMMARY"
rc=0
step() {	# NAME CMD...
	local n=$1; shift
	case " $STEPS " in *" $n "*) ;; *) return 0 ;; esac
	if (cd "$R" && "$@") > "$LOGD/$n.log" 2>&1; then
		echo "PASS $n" | tee -a "$SUMMARY"
	else
		echo "FAIL $n (log: $LOGD/$n.log)" | tee -a "$SUMMARY"
		rc=1
	fi
}
step image sh -c "tools/test_image.sh && tools/test_fb_show.sh && tools/test_boot_logo.sh && tools/test_progress.sh && tools/test_recovery_pins.sh"
step moonraker tools/test_moonraker.sh
step moonraker-py sh -c "python3 -I tools/test_moonraker_dbus.py && python3 -I tools/test_moonraker_readonly.py && python3 -I tools/test_moonraker_metadata.py"
step wizard tools/test_wizard.sh
step mcu sh -c "tools/test_mcu.sh && bash tools/test_ifs_flash.sh && python3 tools/test_flash_tools.py"
# autobuild's swu_job, then the recovery OS installing that update
mkdir -p "$W/swu"
VER=$(tar -xOf "$MAINTAR" ./etc/kiln-version 2>/dev/null | sed -n 's/^VERSION=//p')
step recovery sh -c "tools/make_swu.sh -r buildroot/output/images/rootfs.squashfs -K -V '${VER:-dev}' --both -o '$W/swu/test.swu' && tools/test_recovery.sh '$W/swu/test.swu'"
step root-password-images sh -c 'for t in buildroot/output/target buildroot/output-recovery/target; do
	[ -f "$t/usr/lib/ad5x/rootpw.sh" ] || { echo "$t: no usr/lib/ad5x/rootpw.sh"; exit 1; }
	tools/test_root_password.sh --busybox "$t" || exit 1
done'
echo "summary: $SUMMARY"
exit $rc
