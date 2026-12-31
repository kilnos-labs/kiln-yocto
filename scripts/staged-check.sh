#!/bin/bash
# The staged files carry exactly the images that were built and tested (the
# printers of printers.sh: built, no test starts them); runs
# on the build machine:
#   cat printers.sh staged-check.sh | bash -s -- VERSION DIR ROUND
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
member() { cpio -i --quiet --to-stdout "$2" < "$1" 2>/dev/null; }	# SWU FILE
is_for() {	# SWU ID
	if member "$1" sw-description | grep -qF "kiln_device = \"$2\";"; then echo "  ok   ${1##*/} is for $2"
	else echo "  FAIL ${1##*/} isn't for $2"; fail=1; fi
}
is_for "$A-update.swu" ad5x
# The printers of printers.sh: the files of their manifest line and no other
# (so no old name either), the built image in each
for p in $(printer_ids); do
	printer "$p"
	q=$(h < "$Y/$P_IMAGE")
	files=$(sed -n "s/^device=$p //p" "$D/manifest.txt")
	have=$(cd "$D" && printf '%s ' kiln-os-*"$p"*)
	if [ -n "$files" ] && [ "$(printf '%s\n' $files | sort)" = "$(printf '%s\n' $have | sort)" ]; then echo "  ok   $p: $files"
	else echo "  FAIL $p: staged $have, manifest $files"; fail=1; fi
	for f in $files; do
		case $f in
		*-update.swu) same "$f: the built image" "$(member "$D/$f" rootfs.squashfs | h)" "$q"; is_for "$D/$f" "$p" ;;
		*-update.squashfs) same "$f: the built image" "$(h < "$D/$f")" "$q" ;;
		*-update.ext4.xz) same "$f: the built image" "$(xz -dc "$D/$f" | h)" "$q" ;;
		# release-job.sh compared the card's slot A with the image
		*-install.img.xz) same "$f: the built card image" "$(h < "$D/$f")" "$(h < "$Y/$P_OUT/$p-sdcard.img.xz")" ;;
		*-update.tar) same "$f: the built system" "$(tar -xOf "$D/$f" rootfs.tar.gz | gzip -dc | h)" "$q" ;;
		*-install.zip)
			[ "${P_IMAGE##*.}" != tar ] || {	# the stick file is the update file
				same "$f: the update file" "$(unzip -p "$D/$f" "${f%.zip}/Adventurer5M-kiln-$V.tgz" | h)" "$(h < "$D/${f%-install.zip}-update.tar")"
				continue
			}
			same "$f: the built image" "$(unzip -p "$D/$f" "${f%.zip}/rootfs.squashfs" | h)" "$q" ;;
		*) echo "  FAIL $f: no check for it here"; fail=1 ;;
		esac
	done
done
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
