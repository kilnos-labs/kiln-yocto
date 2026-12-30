#!/bin/bash
# The staged files carry exactly the images that were built and tested; runs
# on the build machine:
#   staged-check.sh VERSION DIR ROUND
set -u
V=$1 D=$2 T=/mnt/scratch/kiln-testbuild/yocto-tests/$3
A=$D/kiln-os-$V-flashforge-ad5x E=$D/kiln-os-$V-elegoo-neptune4max O=$D/kiln-os-$V
Y=/mnt/scratch/kiln-yocto/tmp
h() { sha256sum | cut -c1-64; }
fail=0
same() {	# WHAT SHA1 SHA2 (never two empty inputs)
	if [ "$2" = "$3" ] && [ "$2" != "$(h < /dev/null)" ]; then echo "  ok   $1 ${2:0:16}"
	else echo "  FAIL $1 $2 != $3"; fail=1; fi
}
sq=$(h < $Y/kiln/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo)
rq=$(h < $Y/kiln-ad5x-recovery/deploy/images/ad5x/ad5x-recovery/rootfs.squashfs)
nq=$(h < $Y/kiln/deploy/images/neptune4max/neptune4max-out/neptune4max-system.squashfs)
same "update.zip: the built main image" "$(unzip -p "$A-update.zip" rootfs.squashfs | h)" "$sq"
same "install.zip: the built recovery" "$(unzip -p "$A-install.zip" ad5x-install/recovery.squashfs | h)" "$rq"
same "install.zip: update.zip in it" "$(unzip -p "$A-install.zip" "ad5x-install/ad5x-main-$V.zip" | h)" "$(h < "$A-update.zip")"
same "Neptune update: the built image" "$(h < "$E-update.squashfs")" "$nq"
# The old names: in a stable release, not in a release candidate
case $V in
*-rc*)
	for f in neptune4max-update.squashfs update.zip update.swu; do
		if [ -e "$O-$f" ]; then echo "  FAIL old name $f in a release candidate"; fail=1; else echo "  ok   no old name $f"; fi
	done ;;
*)
	same "old Neptune name" "$(h < "$O-neptune4max-update.squashfs")" "$nq"
	same "old update.zip name" "$(h < "$O-update.zip")" "$(h < "$A-update.zip")"
	same "old update.swu name" "$(h < "$O-update.swu")" "$(h < "$A-update.swu")" ;;
esac
same "tested main image" "$(h < "$T/t/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo")" "$sq"
same "tested recovery" "$(h < "$T/tr/deploy/images/ad5x/ad5x-recovery/rootfs.squashfs")" "$rq"
same "tested Neptune image" "$(h < "$T/n4m/neptune4max-system.squashfs")" "$nq"
(cd "$D" && sha256sum -c --quiet SHA256SUMS && cd sources && sha256sum -c --quiet SHA256SUMS) && echo "  ok   SHA256SUMS" || { echo "  FAIL SHA256SUMS"; fail=1; }
echo "staged-check: $([ $fail = 0 ] && echo PASS || echo FAIL)"
exit $fail
