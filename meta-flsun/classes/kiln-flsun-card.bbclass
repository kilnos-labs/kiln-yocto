# The card image and the update of an FLSUN printer: the board's own
# post-image.sh and image/assemble.sh (kiln-os, buildroot/board/<printer>) run
# unchanged on the Yocto outputs, through a small shim of the Buildroot output
# folders they read. Results in DEPLOY_DIR_IMAGE/<printer>-out:
#   <printer>-sdcard.img.xz     the card image (install)
#   <printer>-system.ext4.xz    the system alone (update), .sha256 of the ext4
#   kiln-version, SHA256SUMS, and what else the board's script makes
# The recipe sets:
#   KILN_CARD_ENV      the prefix of assemble.sh's variables (T1, V400)
#   KILN_CARD_LOADER   the boot loader's folder in DEPLOY_DIR_IMAGE
#   KILN_CARD_IMAGES   files of DEPLOY_DIR_IMAGE that post-image.sh reads
#   KILN_CARD_TARGET   files of the image's tree that the scripts read
inherit deploy nopackages python3native
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"
INHIBIT_DEFAULT_DEPS = "1"
PACKAGE_ARCH = "${MACHINE_ARCH}"
DEPENDS = "genimage-native dosfstools-native mtools-native u-boot-tools-native dtc-native \
	python3-pillow-native xz-native zstd-native"
KILN_CARD_IMAGES ??= ""
# (?=, not ??=: += in a recipe would replace a ??= default)
KILN_CARD_TARGET ?= "./etc/kiln-version ./usr/share/kiln/boot.scr"
KILN_CARD_IMAGE = "kiln-image-${KILN_PRINTER}"
# What the two scripts read of the board's folder
KILN_CARD_FILES ??= "${@' '.join(d.getVar('KILN_CARD_BOARD') + '/' + f + ':True' for f in d.getVar('KILN_CARD_READS').split())}"
KILN_CARD_READS ?= "post-image.sh image device.toml"
KILN_CARD_BOARD = "${KILN_SRC}/buildroot/board/${KILN_PRINTER}"
do_deploy[depends] += "${KILN_CARD_IMAGE}:do_image_complete"
do_deploy[file-checksums] += "${KILN_CARD_FILES} \
	${KILN_SRC}/buildroot/package/flsun-system:True ${KILN_SRC}/buildroot/package/${KILN_PRINTER}-system:True \
	${KILN_SRC}/buildroot/configs/${KILN_PRINTER}_defconfig:True ${KILN_SRC}/tools/make_defconfig.py:True"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install[noexec] = "1"
B = "${WORKDIR}/build"

do_deploy() {
	D_=${DEPLOY_DIR_IMAGE}
	SYS=${B}/sys LOADER=${B}/loader WORK=${B}/work OUT=${B}/out
	rm -rf ${B}
	mkdir -p $SYS/images $SYS/target $SYS/host/bin $SYS/host/sbin $LOADER $WORK $OUT
	cp -L --sparse=always $D_/${KILN_CARD_IMAGE}-${MACHINE}.rootfs.ext4 $SYS/images/rootfs.ext4
	zstd -dcf $D_/${KILN_CARD_IMAGE}-${MACHINE}.rootfs.tar.zst |
		tar -x -C $SYS/target ${KILN_CARD_TARGET}
	for f in ${KILN_CARD_IMAGES}; do cp -L $D_/$f $SYS/images/; done
	cp -R $D_/${KILN_CARD_LOADER} $LOADER/out
	for t in mkimage genimage mcopy mmd mdir; do
		p=$(command -v $t) || bbfatal "no $t"
		ln -s $p $SYS/host/bin/$t
	done
	for t in mkdosfs mkfs.vfat mkfs.fat; do
		p=$(command -v $t) || bbfatal "no $t"
		ln -s $p $SYS/host/sbin/$t
	done
	export SOURCE_DATE_EPOCH=${KILN_DATE_EPOCH}
	env BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot HOST_DIR=$SYS/host TARGET_DIR=$SYS/target \
		BINARIES_DIR=$SYS/images PYTHONDONTWRITEBYTECODE=1 \
		sh -e ${KILN_CARD_BOARD}/post-image.sh $SYS/images
	env ${KILN_CARD_ENV}_SYSTEM=$SYS ${KILN_CARD_ENV}_UBOOT_WORK=$LOADER \
		${KILN_CARD_ENV}_WORK=$WORK ${KILN_CARD_ENV}_OUT=$OUT PYTHONDONTWRITEBYTECODE=1 \
		bash ${KILN_CARD_BOARD}/image/assemble.sh
	rm -rf ${DEPLOYDIR}/${KILN_PRINTER}-out
	cp -R $OUT ${DEPLOYDIR}/${KILN_PRINTER}-out
	rm -rf ${B}
}
addtask deploy after do_compile before do_build
