#!/bin/bash
# Kiln's own AD5X image tests, unchanged, against the Yocto build's images:
# the image-based steps of tools/autobuild.sh test_all, in a copy of the
# Kiln tree whose buildroot/output{,-recovery} hold the Yocto files under
# Buildroot's names (images/rootfs.squashfs, images/rootfs.tar, target/).
#   ad5x-test.sh [LOGDIR]
# Env: KILN (Kiln tree at the commit the images were built from, default
# /scratch/work/kiln-os), T / TR (main and recovery TMPDIRs), STEPS (a
# subset, names as below), SMOKE (rootfs-smoke.sh, default next to this
# script; KILN_SMOKE_LIB and BITBAKE_LIB as it says, default smoke-lib/
# and bitbake-lib/ next to this script when they are there).
# STEPS may also name single Kiln tests, tool:NAME (tools/NAME: .py by
# python3, else bash), each its own step and log, with the image step's
# PATH (native python3, qemu-mipsel). FIRMWARE=DIR: Kiln's git-ignored
# firmware/ download (stock root, stock updater), linked into the copy
# for tests that need it (test_install.sh); never into an image.
# boot-smoke (not Kiln's; added after the first Yocto boot on the printer,
# where no user resolved): the main and recovery images' users resolve
# through their own NSS and their start scripts' programs exist and load,
# under qemu-user. Kiln's steps run the image's programs directly in the
# sandbox, never as the start scripts do (start-stop-daemon -c, nginx's
# user, dropbear's login), so they can't see a lookup that fails.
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
STEPS=${STEPS:-boot-smoke image moonraker moonraker-py wizard mcu recovery root-password-images}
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
# The printers' own files, from the clones beside KILN (kas's) or in PRINTERS
bash "$(dirname "$(realpath "$0")")/kiln-overlay.sh" "$R" "${PRINTERS:-$(dirname "$KILN")}" || die "the printers' own files"
[ -n "${FIRMWARE:-}" ] && { [ -d "$FIRMWARE" ] || die "FIRMWARE: no $FIRMWARE"; rm -rf "$R/firmware"; ln -s "$(realpath "$FIRMWARE")" "$R/firmware"; }
O=$R/buildroot/output OR=$R/buildroot/output-recovery
mkdir -p "$O/images" "$OR" "$O/target" "$OR/target"
ln -s "$MAIN" "$O/images/rootfs.squashfs"
ln -s "$MAINTAR" "$O/images/rootfs.tar"
ln -s "$RECD" "$OR/images"
# target/ as Buildroot leaves it (no device nodes: rootfs.tar has none either)
tar -xf "$MAINTAR" -C "$O/target" --no-same-owner --exclude='./dev/*' || die "can't unpack $MAINTAR"
tar -xf "$RECD/rootfs.tar" -C "$OR/target" --no-same-owner --exclude='./dev/*' || die "can't unpack the recovery tar"
# The Moonraker sources its Python tests read, as on Kiln's builder:
# - buildroot/output/build/moonraker-* (test_moonraker_dbus.py): the patched
#   tree, the Yocto recipe's ${S} (moonraker is in RM_WORK_EXCLUDE)
# - buildroot/dl/moonraker/moonraker-<MOONRAKER_VERSION>.tar.gz
#   (test_moonraker_readonly.py, test_moonraker_metadata.py apply Kiln's
#   patches to it themselves): the Yocto recipe fetches git, so the tarball
#   is made from the fetcher's clone in DL_DIR (git2/, or its mirror tarball)
#   with git archive | gzip -n, which gives GitHub's archive byte for byte;
#   it must match Kiln's moonraker.hash, else no tarball (never the patched
#   tree in its place)
m=$(find "$T/work" -maxdepth 6 -path '*/moonraker/*' -name moonraker -type d \
	-exec test -f '{}/server.py' ';' -print 2>/dev/null | head -1)
[ -n "$m" ] && mkdir -p "$O/build" && ln -s "$(dirname "$m")" "$O/build/moonraker-yocto"
DL=${DL:-/scratch/downloads}
moonraker_tarball() {
	local pkg=$R/buildroot/package/moonraker v want g out
	v=$(sed -n 's/^MOONRAKER_VERSION[[:space:]]*=[[:space:]]*//p' "$pkg/moonraker.mk")
	want=$(awk -v f="moonraker-$v.tar.gz" '$1 == "sha256" && $3 == f { print $2 }' "$pkg/moonraker.hash")
	[ -n "$v" ] && [ -n "$want" ] || { echo "ad5x-test: no MOONRAKER_VERSION/hash in $pkg" >&2; return 1; }
	g=$DL/git2/github.com.Arksine.moonraker.git
	if [ ! -d "$g" ] && [ -f "$DL/git2_github.com.Arksine.moonraker.git.tar.gz" ]; then
		g=$W/moonraker.git
		mkdir -p "$g" && tar -xzf "$DL/git2_github.com.Arksine.moonraker.git.tar.gz" -C "$g" || return 1
	fi
	[ -d "$g" ] || { echo "ad5x-test: no Moonraker clone in $DL (bitbake moonraker -c fetch)" >&2; return 1; }
	out=$R/buildroot/dl/moonraker/moonraker-$v.tar.gz
	mkdir -p "${out%/*}"
	git -c safe.directory="$g" -C "$g" archive --format=tar --prefix="moonraker-$v/" "$v" | gzip -n > "$out" || return 1
	if [ "$(sha256sum < "$out" | cut -d' ' -f1)" != "$want" ]; then
		echo "ad5x-test: moonraker-$v.tar.gz from $g does not match moonraker.hash" >&2
		rm -f "$out"
		return 1
	fi
}
case " $STEPS " in *" moonraker-py "*) moonraker_tarball || die "can't make Moonraker's original tarball" ;; esac
# The build's native tools where the kas container has none (Kiln's builder
# has them installed): unsquashfs and mksquashfs with LZO (make_swu.sh,
# test_install.sh); for the image
# step's laptop-side checks python3 with Pillow and Noto Sans
# (test_fb_show.sh, test_boot_logo.sh and test_progress.sh run Pillow and
# make_install_screens.py) and qemu-mipsel (test_progress.sh's image-BusyBox
# shell; qemu picks the P5600 CPU from the NaN2008 ELF flag)
NS=$T/sysroots/x86_64/usr/bin
# (else this machine's, when it has one: a test round's copy without the sysroot)
# unsquashfs, and mksquashfs (test_install.sh builds a private image with LZO)
for t_ in unsquashfs mksquashfs; do
	US_=$NS/$t_; [ -x "$US_" ] || US_=$(command -v $t_ || true)
	[ -n "$US_" ] && mkdir -p "$O/host/bin" && ln -s "$US_" "$O/host/bin/$t_"
done
NB=$W/native-bin
mkdir -p "$NB"
command -v qemu-mipsel-static > /dev/null || command -v qemu-mipsel > /dev/null ||
	{ [ -x "$NS/qemu-mipsel" ] && ln -s "$NS/qemu-mipsel" "$NB/qemu-mipsel"; }
FONTS=$T/sysroots/x86_64/usr/share/kiln-fonts-noto
case " $STEPS " in *" image "*|*" tool:"*|*" kiln-list "*)
	{ "$NS/python3-native/python3" -c 'from PIL import ImageFont, _imagingft' 2>/dev/null &&
		[ -f "$FONTS/NotoSans-Regular.ttf" ]; } ||
		die "no Pillow with FreeType or no Noto fonts in the native sysroot (bitbake build-sysroots -c build_native_sysroot)"
	cat > "$NB/python3" <<NATIVEPY
#!/bin/sh
# make_install_screens.py with the build's fonts (make_logo.FONTS)
case "\${1:-}" in
*make_install_screens.py)
	exec "$NS/python3-native/python3" -c '
import runpy, sys
sys.path.insert(0, sys.argv[1].rsplit("/", 1)[0] if "/" in sys.argv[1] else ".")
import make_logo
make_logo.FONTS = "$FONTS"
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "\$@" ;;
esac
exec "$NS/python3-native/python3" "\$@"
NATIVEPY
	chmod 0755 "$NB/python3" ;;
esac

mkdir -p "$LOGD"
SUMMARY=$LOGD/summary.txt
: > "$SUMMARY"
rc=0
# Progress for the build-status feed: PROGRESS (default progress.json next
# to LOGDIR, in the round's folder), written whole (tmp + rename, 0644)
# at each step's start and end; round: the round's folder name
PROGRESS=${PROGRESS:-$(dirname "$LOGD")/progress.json}
ROUND=${ROUND:-$(basename "$(dirname "$LOGD")")}
steps_total=0; for w_ in $STEPS; do steps_total=$((steps_total + 1)); done
steps_done=0 steps_failed=0
progress() {	# CURRENT
	local t=$PROGRESS.tmp.$$
	printf '{"round": "%s", "steps_total": %d, "steps_done": %d, "current": "%s", "failed": %d, "updated": "%s"}\n' \
		"$ROUND" "$steps_total" "$steps_done" "$1" "$steps_failed" "$(date -Is)" > "$t" 2>/dev/null &&
		chmod 0644 "$t" && mv -f "$t" "$PROGRESS" || rm -f "$t"
}
progress ""
step() {	# NAME CMD...
	local n=$1; shift
	case " $STEPS " in *" $n "*) ;; *) return 0 ;; esac
	progress "$n"
	if (cd "$R" && "$@") > "$LOGD/$n.log" 2>&1; then
		echo "PASS $n" | tee -a "$SUMMARY"
	else
		echo "FAIL $n (log: $LOGD/$n.log)" | tee -a "$SUMMARY"
		rc=1 steps_failed=$((steps_failed + 1))
	fi
	steps_done=$((steps_done + 1))
	progress ""
}
# The image step with the native python3 (Pillow) and qemu-mipsel first in
# PATH; test_progress.sh's screenshots in LOGDIR, not in HOME
SMOKE=${SMOKE:-$(dirname "$(realpath "$0")")/rootfs-smoke.sh}
# A test round's copy keeps the check's module and bitbake's lib next to
# this script (smoke-lib/, bitbake-lib/): used when not set
here_=$(dirname "$(realpath "$0")")
[ -n "${KILN_SMOKE_LIB:-}" ] || [ ! -d "$here_/smoke-lib/kiln" ] || export KILN_SMOKE_LIB=$here_/smoke-lib
[ -n "${BITBAKE_LIB:-}" ] || [ ! -d "$here_/bitbake-lib" ] || export BITBAKE_LIB=$here_/bitbake-lib
QM=$(command -v qemu-mipsel-static || command -v qemu-mipsel || echo "$NS/qemu-mipsel")
step boot-smoke sh -c "'$SMOKE' buildroot/output/target '$QM' && '$SMOKE' buildroot/output-recovery/target '$QM'"
step image env PATH="$NB:$PATH" SHOTS="$LOGD/progress-shots" sh -c "tools/test_image.sh && tools/test_fb_show.sh && tools/test_boot_logo.sh && tools/test_progress.sh && tools/test_recovery_pins.sh"
step moonraker tools/test_moonraker.sh
step moonraker-py sh -c "python3 -I tools/test_moonraker_dbus.py && python3 -I tools/test_moonraker_readonly.py && python3 -I tools/test_moonraker_metadata.py"
step wizard tools/test_wizard.sh
step mcu sh -c "tools/test_mcu.sh && bash tools/test_ifs_flash.sh && python3 tools/test_flash_tools.py"
# autobuild's swu_job, then the recovery OS installing that update
mkdir -p "$W/swu"
VER=$(tar -xOf "$MAINTAR" ./etc/kiln-version 2>/dev/null | sed -n 's/^VERSION=//p')
# the .swu normalized as the release's (release-normalize.py: fixed cpio
# mtimes and inode numbers), so the recovery installs what ships
NORM=${NORM:-$(dirname "$(realpath "$0")")/release-normalize.py}
EPOCH=$(git -c safe.directory='*' -C "$KILN" log -1 --format=%ct 2>/dev/null || echo 1700000000)
step recovery sh -c "tools/make_swu.sh -r buildroot/output/images/rootfs.squashfs -K -V '${VER:-dev}' --both -o '$W/swu/test.swu' && python3 -I '$NORM' $EPOCH '$W/swu/test.swu' && tools/test_recovery.sh '$W/swu/test.swu'"
step root-password-images sh -c 'for t in buildroot/output/target buildroot/output-recovery/target; do
	[ -f "$t/usr/lib/ad5x/rootpw.sh" ] || { echo "$t: no usr/lib/ad5x/rootpw.sh"; exit 1; }
	tools/test_root_password.sh --busybox "$t" || exit 1
done'
# kiln-list: Kiln's whole list, the steps that need the images, several at
# once (scripts/kiln-steps.sh; from scripts/kiln-tests.sh)
case " $STEPS " in *" kiln-list "*)
	moonraker_tarball || die "can't make Moonraker's original tarball"
	mkdir -p "$O/build/klipper-yocto"
	cp -a "$O/target/usr/lib/klipper/klippy" "$O/build/klipper-yocto/klippy"
	find "$O/build/klipper-yocto" -name __pycache__ -prune -exec rm -rf {} +
	export PATH="$NB:$PATH"
	PHASE=images SCRIPTS=$here_
	. "$here_/kiln-steps.sh"
	exit "$rc" ;;
esac
for w in $STEPS; do
	case $w in
	tool:*.py) step "$w" env PATH="$NB:$PATH" python3 "tools/${w#tool:}" ;;
	tool:*) step "$w" env PATH="$NB:$PATH" bash "tools/${w#tool:}" ;;
	esac
done
progress "end"
echo "summary: $SUMMARY"
exit $rc
