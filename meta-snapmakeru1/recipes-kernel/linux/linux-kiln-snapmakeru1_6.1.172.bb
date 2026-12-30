SUMMARY = "Rockchip's Linux 6.1 for the Snapmaker U1 (Kiln OS board/snapmakeru1/linux)"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

inherit kernel

# develop-6.1 of 2026 (6.1.172): the RK3562 is not in mainline Linux with
# what this board needs (VOP2 RGB output for its panel, the MCU panel driver)
# The one commit only: the whole history is several GB
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
SRC_URI = "git://github.com/rockchip-linux/kernel.git;protocol=https;nobranch=1"
SRCREV = "77168c8d5ab82399f65a80e9f807b50ba37cf483"
S = "${UNPACKDIR}/${BP}"

COMPATIBLE_MACHINE = "snapmakeru1"
LINUX_VERSION = "${PV}"
KERNEL_VERSION_SANITY_SKIP = "1"

KILN_PATCH_PKG = "linux"
KILN_BOARD = "${KILN_SRC}/buildroot/board/snapmakeru1"
SRC_URI += "${@' '.join('file://' + p for p in sorted(__import__('glob').glob(d.getVar('KILN_BOARD') + '/linux/patches/6.1/*.patch')))}"
ERROR_QA:remove = "patch-status"

# The BSP's configs, then the board's; sim.config: the simulator's hardware
KILN_KFRAGMENTS = "${KILN_BOARD}/linux/snapmakeru1.config ${KILN_BOARD}/linux/sim.config"
do_configure[file-checksums] += "${KILN_BOARD}/linux/snapmakeru1.config:True ${KILN_BOARD}/linux/sim.config:True ${KILN_BOARD}/linux/check-config.sh:True ${KILN_BOARD}/dts/rk3562-snapmaker-u1.dts:True"
DEPENDS += "gzip-native lz4-native"
do_configure[cleandirs] += "${B}"

do_configure:prepend() {
	cp ${KILN_BOARD}/dts/rk3562-snapmaker-u1.dts ${S}/arch/arm64/boot/dts/rockchip/
	cat ${S}/arch/arm64/configs/rockchip_linux_defconfig ${S}/arch/arm64/configs/rk3562.config \
		${KILN_KFRAGMENTS} > ${UNPACKDIR}/defconfig
}
do_configure:append() {
	sh ${KILN_BOARD}/linux/check-config.sh ${B}/.config ${KILN_KFRAGMENTS} ||
		bbfatal "the kernel config lacks options of the board's fragments (above)"
}

# The debug sources (not in the image) hold two generated files that name the
# build folder in a comment
INSANE_SKIP:${PN}-src += "buildpaths"
