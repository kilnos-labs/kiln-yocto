#!/bin/bash
# Kiln's full Neptune 4 Max QEMU test (buildroot/board/neptune4max/test/
# qemu-image-test.sh from the Kiln tree, unchanged) on the Yocto results:
# the eMMC image, system squashfs, recovery and QEMU U-Boot that
# kiln-neptune4max-emmc deploys to neptune4max-out/.
# Runs in the kas container (kas shell kas/neptune4max.yml
# -c "bash /repo/scripts/qemu-image-test.sh"); host tools from the native
# sysroot: first `bitbake qemu-system-native qemu-helper-native` (rebuilds
# QEMU's libraries if a rebuild took them out), then `bitbake build-sysroots`.
set -u
T=/scratch/tmp/kiln
N=$T/sysroots/x86_64
export PATH=$N/usr/bin:$N/usr/sbin:$N/bin:$N/sbin:$PATH
OUT=${N4M_OUT:-$T/deploy/images/neptune4max/neptune4max-out}
export NEPTUNE_TEST_DIR=${NEPTUNE_TEST_DIR:-/scratch/work/qemu-image-test}
for t in qemu-system-aarch64 mcopy mdir zstd ssh ssh-keygen python3 unsquashfs mkimage; do
	command -v $t >/dev/null || { echo "missing $t" >&2; exit 2; }
done
# The tools must also run: a sysroot component taken out by a rebuild (the
# image build doesn't depend on qemu-system-native) leaves QEMU without its
# libraries, and every QEMU check fails at its timeout (2026-12-15: libepoxy)
qemu-system-aarch64 --version >/dev/null || { echo "qemu-system-aarch64 does not run" >&2; exit 2; }
mkimage -V >/dev/null || { echo "mkimage does not run" >&2; exit 2; }
ls -l "$OUT" "$OUT/bootloader/test"
# The builder's Neptune steps (tools/autobuild.sh n4m_build_job/n4m_test_job):
# vendor-free check of the system image (names and types only: the stock
# firmware trees it compares hashes with are local downloads, not in the
# Kiln tree), the boot script in U-Boot, then the whole image
rc=0
if [ "${SKIP_PRE:-}" != 1 ]; then
	echo "=== check_vendor_free.sh --no-stock neptune4max-system.squashfs"
	bash /scratch/work/kiln-os/tools/check_vendor_free.sh --no-stock -q "$OUT/neptune4max-system.squashfs" || rc=1
	echo "=== test_neptune_bootscript.sh"
	bash /scratch/work/kiln-os/tools/test_neptune_bootscript.sh "$OUT/bootloader/test/u-boot-qemu.bin" "$(command -v mkimage)" || rc=1
fi
echo "=== qemu-image-test.sh"
# Kiln's test runs every check even after a boot failed, each waiting up to
# its own limit (SSH/boot waits 300 s): with nothing booting that took 7474 s
# (2026-12-15). A good run takes 809-862 s here: stop it at 1800 s
# Progress for the build-status feed: PROGRESS (default
# /scratch/progress/n4m-test.json), written whole (tmp + rename, 0644) at
# each section ("=== ...") and check (PASS:/FAIL:) of Kiln's test; the
# total is the number of check calls in it
KT=/scratch/work/kiln-os/buildroot/board/neptune4max/test/qemu-image-test.sh
PROGRESS=${PROGRESS:-/scratch/progress/n4m-test.json}
ROUND=${ROUND:-n4m-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$(dirname "$PROGRESS")" 2>/dev/null
progress() {	# DONE FAILED CURRENT TOTAL
	local f=$PROGRESS.tmp.$$
	printf '{"round": "%s", "steps_total": %d, "steps_done": %d, "current": "%s", "failed": %d, "updated": "%s"}\n' \
		"$ROUND" "$4" "$1" "${3//\"/}" "$2" "$(date -Is)" > "$f" 2>/dev/null &&
		chmod 0644 "$f" && mv -f "$f" "$PROGRESS" || rm -f "$f"
}
follow() {	# TOTAL: Kiln's test output in, the same out
	local tot=$1 d=0 f=0 cur= line
	progress 0 0 "" "$tot"
	while IFS= read -r line; do
		printf '%s\n' "$line"
		case $line in
		"=== "*) cur=${line#=== }; progress "$d" "$f" "$cur" "$tot" ;;
		"PASS: "*) d=$((d + 1)); progress "$d" "$f" "$cur" "$tot" ;;
		"FAIL: "*) d=$((d + 1)) f=$((f + 1)); progress "$d" "$f" "$cur" "$tot" ;;
		esac
	done
	progress "$d" "$f" "end" "$tot"
}
timeout -k 30 ${N4M_TEST_TIMEOUT:-1800} bash "$KT" "$OUT" 2>&1 | follow "$(grep -cE '^[[:space:]]*check "' "$KT")"
t=${PIPESTATUS[0]}
[ $t = 124 ] || [ $t = 137 ] && echo "=== qemu-image-test.sh stopped by the ${N4M_TEST_TIMEOUT:-1800} s timeout"
[ $t = 0 ] || rc=1
exit $rc
