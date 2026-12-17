#!/bin/bash
# X2600 smoke test check (goal 2): ELF/MIPS ABI flags of OE's binaries and a
# run under qemu-user. Inside the kas container after
# `bitbake core-image-minimal qemu-native` for MACHINE x2600-smoke.
set -uo pipefail
T=/scratch/tmp/kiln
D=$T/deploy/images/x2600-smoke
Q=$(ls -d $T/work/x86_64-linux/qemu-native/*/sysroot-destdir 2>/dev/null | head -n1)
Q=${Q:-$T/sysroots-components/x86_64/qemu-native}
QM=$(find "$Q" $T/sysroots-components/x86_64/qemu-native -name qemu-mipsel -type f 2>/dev/null | head -n1)
W=/scratch/work/x2600-check
rm -rf "$W"; mkdir -p "$W/root"; cd "$W" || exit 1
TAR=$(ls -t "$D"/core-image-minimal-x2600-smoke*.rootfs.tar.zst | head -n1)
echo "rootfs: $TAR"; echo "qemu-mipsel: $QM"
zstd -dcf "$TAR" | tar -x -C root
for f in bin/busybox.nosuid bin/busybox lib/libc.so.6 lib/ld-linux-mipsn8.so.1 usr/bin/kiln-hello; do
	[ -e "root/$f" ] || { echo "== $f: missing"; continue; }
	echo "== $f"
	readelf -h "root/$f" | grep -E 'Class|Machine|Flags'
	readelf -A "root/$f" | grep -E 'ISA:|GPR size|CPR1 size|FP ABI|ISA Extension|ASEs'
	readelf -l "root/$f" | grep -o 'interpreter: [^]]*' || true
done
ls -l root/lib/ld-* 2>/dev/null
echo "== run: qemu-mipsel -cpu P5600"
"$QM" -cpu P5600 -L root root/usr/bin/kiln-hello; echo "exit $?"
"$QM" -cpu P5600 -L root root/bin/busybox.nosuid echo "busybox runs" 2>/dev/null || "$QM" -cpu P5600 -L root root/bin/busybox echo "busybox runs"; echo "exit $?"
echo "== negative control: qemu-mipsel -cpu 24Kf (no NaN2008, FR=0)"
"$QM" -cpu 24Kf -L root root/usr/bin/kiln-hello; echo "exit $?"
