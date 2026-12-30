SUMMARY = "Rockchip's Linux 6.1 for the FLSUN T1 Pro (Kiln OS board/flsunt1/linux)"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

inherit kernel

# develop-6.1 of 2026 (6.1.172), the commit the Snapmaker U1's kernel has
# too. The one commit only: the whole history is several GB
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
SRC_URI = "git://github.com/rockchip-linux/kernel.git;protocol=https;nobranch=1"
SRCREV = "77168c8d5ab82399f65a80e9f807b50ba37cf483"
S = "${UNPACKDIR}/${BP}"

COMPATIBLE_MACHINE = "flsunt1"
LINUX_VERSION = "${PV}"
KERNEL_VERSION_SANITY_SKIP = "1"

KILN_BOARD = "${KILN_SRC}/buildroot/board/flsunt1"
SRC_URI += "${@' '.join('file://' + p for p in sorted(__import__('glob').glob(d.getVar('KILN_BOARD') + '/linux/patches/6.1/*.patch')))}"
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"

DEPENDS += "gzip-native lz4-native openssl-native"
do_configure[file-checksums] += "${KILN_BOARD}/linux/flsunt1.config:True ${KILN_BOARD}/dts/rv1109-flsun-t1pro.dts:True"
do_configure[cleandirs] += "${B}"
# The BSP's rv1126_defconfig, then the board's fragment (Buildroot's
# BR2_LINUX_KERNEL_DEFCONFIG and CONFIG_FRAGMENT_FILES)
do_configure:prepend() {
	cp ${KILN_BOARD}/dts/rv1109-flsun-t1pro.dts ${S}/arch/arm/boot/dts/
	cat ${S}/arch/arm/configs/rv1126_defconfig ${KILN_BOARD}/linux/flsunt1.config > ${UNPACKDIR}/defconfig
}
do_configure:append() {
	grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set)' ${KILN_BOARD}/linux/flsunt1.config |
	while read -r l; do
		grep -qxF "$l" ${B}/.config && continue
		case $l in
		"# "*) s=${l#"# "}; s=${s%% *}; grep -q "^$s=" ${B}/.config || continue ;;
		esac
		bbwarn "the kernel config lost the fragment's: $l"
	done
}

# The debug sources (not in the image) hold generated files that name the
# build folder in a comment
INSANE_SKIP:${PN}-src += "buildpaths"
