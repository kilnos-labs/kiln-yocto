SUMMARY = "The Neptune 4 Max eMMC image and update images, by Kiln's image/assemble.sh"
DESCRIPTION = "Runs buildroot/board/neptune4max/image/assemble.sh unchanged on the \
Yocto outputs (system squashfs, recovery bundle, boot loader, MCU firmware), through a \
small shim of the Buildroot output folders it reads. Results in \
DEPLOY_DIR_IMAGE/neptune4max-out (the folder qemu-image-test.sh takes)."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"
INHIBIT_DEFAULT_DEPS = "1"
PACKAGE_ARCH = "${MACHINE_ARCH}"
inherit deploy nopackages
DEPENDS = "genimage-native dosfstools-native mtools-native e2fsprogs-native zstd-native \
	util-linux-native u-boot-tools-native"
do_deploy[depends] += "kiln-image-neptune4max:do_image_complete u-boot-kiln-neptune4max:do_deploy \
	neptune4max-mcu-firmware:do_deploy"
do_deploy[mcdepends] = "mc::${MACHINE}-recovery:kiln-image-neptune4max-recovery:do_image_complete"
do_deploy[file-checksums] += "${KILN_SRC}/buildroot/board/neptune4max/image:True ${KILN_SRC}/buildroot/board/neptune4max/boot.cmd:True"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install[noexec] = "1"
B = "${WORKDIR}/build"

do_deploy() {
	D_=${DEPLOY_DIR_IMAGE}
	SYS=${B}/sys REC=${B}/rec WORK=${B}/work OUT=${B}/out
	rm -rf ${B} && mkdir -p $SYS/images $SYS/target $SYS/host/bin $SYS/host/sbin $REC/images $WORK $OUT
	# The system: squashfs, and the two files assemble.sh reads from target/
	cp -L $D_/kiln-image-neptune4max-${MACHINE}.rootfs.squashfs-zst $SYS/images/rootfs.squashfs
	zstd -dcf $D_/kiln-image-neptune4max-${MACHINE}.rootfs.tar.zst |
		tar -x -C $SYS/target ./etc/kiln-version ./usr/share/kiln/recovery
	cp -R $D_/mcu-firmware $SYS/images/mcu-firmware
	for t in mkimage genimage mcopy mmd mdir mkdosfs mkfs.vfat; do
		p=$(command -v $t) || bbfatal "no $t"
		ln -s $p $SYS/host/bin/$t
	done
	for t in mke2fs sfdisk; do
		p=$(command -v $t) || bbfatal "no $t"
		ln -s $p $SYS/host/sbin/$t
	done
	# The recovery bundle (multiconfig neptune4max-recovery)
	cp -R ${KILN_RECOVERY_TMPDIR}/deploy/images/${MACHINE}/neptune-recovery $REC/images/neptune-recovery
	# The boot loader
	cp -R $D_/bootloader $OUT/bootloader
	env N4M_SYSTEM=$SYS N4M_RECOVERY=$REC N4M_WORK=$WORK N4M_OUT=$OUT \
		SOURCE_DATE_EPOCH=${KILN_DATE_EPOCH} \
		bash ${KILN_SRC}/buildroot/board/neptune4max/image/assemble.sh
	rm -rf ${DEPLOYDIR}/neptune4max-out
	cp -R $OUT ${DEPLOYDIR}/neptune4max-out
}
addtask deploy after do_compile before do_build

# What goes into the eMMC image built completely: licence files
# (do_populate_lic), SPDX documents and the image's licence manifests
# (do_populate_lic_deploy, image SBOM) run before each one's do_build
do_build[depends] += "kiln-image-neptune4max:do_build u-boot-kiln-neptune4max:do_build \
	neptune4max-mcu-firmware:do_build"
do_build[mcdepends] += "mc::${MACHINE}-recovery:kiln-image-neptune4max-recovery:do_build"
