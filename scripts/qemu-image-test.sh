#!/bin/bash
# Kiln's full Neptune 4 Max QEMU test (buildroot/board/neptune4max/test/
# qemu-image-test.sh from the Kiln tree, unchanged) on the Yocto results:
# the eMMC image, system squashfs, recovery and QEMU U-Boot that
# kiln-neptune4max-emmc deploys to neptune4max-out/.
# Runs in the kas container (scripts/tower-build.sh shell kas/neptune4max.yml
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
timeout -k 30 ${N4M_TEST_TIMEOUT:-1800} bash /scratch/work/kiln-os/buildroot/board/neptune4max/test/qemu-image-test.sh "$OUT"
t=$?
[ $t = 124 ] || [ $t = 137 ] && echo "=== qemu-image-test.sh stopped by the ${N4M_TEST_TIMEOUT:-1800} s timeout"
[ $t = 0 ] || rc=1
exit $rc
