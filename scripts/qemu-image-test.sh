#!/bin/bash
# Kiln's full Neptune 4 Max QEMU test (buildroot/board/neptune4max/test/
# qemu-image-test.sh from the Kiln tree, unchanged) on the Yocto results:
# the eMMC image, system squashfs, recovery and QEMU U-Boot that
# kiln-neptune4max-emmc deploys to neptune4max-out/.
# Runs in the kas container (scripts/tower-build.sh shell kas/neptune4max.yml
# -c "bash /repo/scripts/qemu-image-test.sh"); host tools from the native
# sysroot (bitbake build-sysroots, as scripts/qemu-n4m-test.sh).
set -u
T=/scratch/tmp/kiln
N=$T/sysroots/x86_64
export PATH=$N/usr/bin:$N/usr/sbin:$N/bin:$N/sbin:$PATH
OUT=$T/deploy/images/neptune4max/neptune4max-out
export NEPTUNE_TEST_DIR=/scratch/work/qemu-image-test
for t in qemu-system-aarch64 mcopy mdir zstd ssh ssh-keygen python3; do
	command -v $t >/dev/null || { echo "missing $t" >&2; exit 2; }
done
ls -l "$OUT" "$OUT/bootloader/test"
exec bash /kiln/buildroot/board/neptune4max/test/qemu-image-test.sh "$OUT"
