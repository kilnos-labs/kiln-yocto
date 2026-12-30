SUMMARY = "The FLSUN V400's boot loader as Kiln builds it (board/flsunv400/uboot/build.sh)"
DESCRIPTION = "Mainline TF-A (BL31) and U-Boot (SPL and U-Boot proper) with Kiln's patches for \
the Speeder Pad: u-boot-sunxi-with-spl.bin, the card's boot code at 8 KiB. No closed file."
LICENSE = "GPL-2.0-or-later & BSD-3-Clause"
LIC_FILES_CHKSUM = "file://Licenses/README;md5=2ca5f2c35c8cc335f0a19756634782f1 \
	file://../tf-a/docs/license.rst;md5=ced8bb28ed6b08efddd6de5401f8b61b"
PV = "2027.01+git"
KILN_UBOOT = "${KILN_SRC}/buildroot/board/flsunv400/uboot"
SRC_URI = "git://github.com/u-boot/u-boot.git;protocol=https;nobranch=1;name=uboot;destsuffix=u-boot \
	git://github.com/ARM-software/arm-trusted-firmware.git;protocol=https;nobranch=1;name=tfa;destsuffix=tf-a \
	git://git.kernel.org/pub/scm/utils/dtc/dtc.git;protocol=https;nobranch=1;name=dtc;destsuffix=tf-a/contrib/dtc \
	${@' '.join('file://' + p for p in sorted(__import__('glob').glob(d.getVar('KILN_UBOOT') + '/patches/*.patch')))} \
	${@' '.join('file://' + p + ';patchdir=../tf-a' for p in sorted(__import__('glob').glob(d.getVar('KILN_UBOOT') + '/tfa-*.patch')))}"
SRCREV_uboot = "2b2a68fd2c84d9a75fa39025cb9168cf7f3def86"
SRCREV_tfa = "87cc230066271910096e025cf07376dba6c361d8"
# TF-A's submodule contrib/dtc at that commit
SRCREV_dtc = "8f48565e5cfedc74d3f7512f1e0188e9d85dc1de"
SRCREV_FORMAT = "uboot"
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
# U-Boot's commit date (build.sh: git log -1 --format=%ct)
UBOOT_EPOCH = "1797521262"
require recipes-bsp/toolchain/flsunv400-toolchain.inc
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"
inherit deploy nopackages python3native pkgconfig
S = "${UNPACKDIR}/u-boot"
B = "${WORKDIR}/build"
DEPENDS = "bc-native bison-native flex-native dtc-native openssl-native gnutls-native \
	util-linux-native python3-setuptools-native swig-native python3-pyelftools-native python3-pyyaml-native"

do_configure[noexec] = "1"
do_compile[cleandirs] = "${B}"
do_compile() {
	a64_env
	export SOURCE_DATE_EPOCH=${UBOOT_EPOCH}
	make -C ${UNPACKDIR}/tf-a ${PARALLEL_MAKE} CROSS_COMPILE=${A64CROSS} BUILD_BASE=${B}/tf-a \
		PLAT=sun50i_a133 DEBUG=1 LOG_LEVEL=40 PRELOADED_BL33_BASE=0x4a004000 \
		BUILD_STRING=kiln BUILD_MESSAGE_TIMESTAMP='"kiln"' bl31
	BL31=${B}/tf-a/sun50i_a133/debug/bl31.bin
	[ -s $BL31 ] || bbfatal "TF-A made no bl31.bin"
	U='make -C ${S} O=${B}/u-boot CROSS_COMPILE=${A64CROSS} PYTHON=python3'
	export STAGING_INCDIR=${STAGING_INCDIR_NATIVE} STAGING_LIBDIR=${STAGING_LIBDIR_NATIVE}
	$U HOSTCC="${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS}" flsun-speeder-pad-chain_defconfig
	$U HOSTCC="${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS}" ${PARALLEL_MAKE} BL31=$BL31 SCP=/dev/null
	[ -s ${B}/u-boot/u-boot-sunxi-with-spl.bin ] || bbfatal "no u-boot-sunxi-with-spl.bin"
}
do_install[noexec] = "1"
do_deploy() {
	o=${DEPLOYDIR}/flsunv400-bootloader
	rm -rf $o && install -d $o
	install -m 0644 ${B}/u-boot/u-boot-sunxi-with-spl.bin $o/
	(cd $o && sha256sum u-boot-sunxi-with-spl.bin > SHA256SUMS)
}
addtask deploy after do_compile before do_build
