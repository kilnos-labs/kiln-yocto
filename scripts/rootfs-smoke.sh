#!/bin/bash
# Boot smoke check of an unpacked or packed Kiln OS image, outside a build:
# the same check as the build's do_kiln_rootfs_smoke (users resolve
# through the image's NSS, start-script programs exist and load), for a
# release file a test round got (update zip's squashfs, recovery squashfs).
#   scripts/rootfs-smoke.sh IMAGE.squashfs|ROOTFS-DIR QEMU [OPTIONAL...]
# QEMU: qemu-mipsel (AD5X) or qemu-aarch64 (Neptune), user mode. Needs
# unsquashfs for a squashfs; BITBAKE_LIB (bitbake's lib folder) for the
# exact shell parse (else the rough scan only).
# KILN_SMOKE_LIB: the folder holding kiln/rootfs_smoke.py (default this
# repo's meta-kiln/lib). Exit 0 PASS, 1 problems, 2 usage.
set -eu
[ $# -ge 2 ] || { sed -n 2,10p "$0"; exit 2; }
img=$1 qemu=$2; shift 2
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=
trap '[ -z "$tmp" ] || rm -rf "$tmp"' EXIT
if [ -d "$img" ]; then
	root=$img
else
	tmp=$(mktemp -d)
	unsquashfs -q -n -d "$tmp/r" "$img" >/dev/null
	root=$tmp/r
fi
export KILN_ROOTFS_SMOKE_OPTIONAL="taskset /usr/libexec/kiln-sound-pcm $*"
PYTHONPATH=${KILN_SMOKE_LIB:-$here/meta-kiln/lib} "${PYTHON:-python3}" -m kiln.rootfs_smoke "$root" "$qemu"
