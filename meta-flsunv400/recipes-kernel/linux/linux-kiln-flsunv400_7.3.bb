SUMMARY = "Mainline Linux 7.3 for the FLSUN V400's Speeder Pad (Kiln OS board/flsunv400/linux)"
DESCRIPTION = "An arm64 kernel under the 32-bit system, so not OE's kernel class: the steps of \
board/flsunv400/linux/build.sh with its toolchain. Image, device tree and the modules the image \
needs, as a package and in DEPLOY_DIR_IMAGE/flsunv400-kernel, the folder post-build.sh reads \
(V400_KERNEL_OUT)."
HOMEPAGE = "https://www.kernel.org"
SECTION = "kernel"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"
PROVIDES = "virtual/kernel"

KILN_BOARD = "${KILN_SRC}/buildroot/board/flsunv400"
SRC_URI = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${PV}.tar.xz;name=linux \
	${@' '.join('file://' + p for p in sorted(__import__('glob').glob(d.getVar('KILN_BOARD') + '/linux/patches/*.patch')))} \
	file://flsunv400/linux/logo_linux_clut224.ppm.gz;subdir=kiln;unpack=0"
SRC_URI[linux.sha256sum] = "87363c24f10e06321eb362765521094e94471f6bff8bce2d6b3e40f39f004953"
require recipes-bsp/toolchain/flsunv400-toolchain.inc
FILESEXTRAPATHS:prepend := "${KILN_SRC}/buildroot/board:"
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"
inherit deploy pkgconfig
S = "${UNPACKDIR}/linux-${PV}"
B = "${WORKDIR}/build"
DEPENDS = "bc-native bison-native flex-native openssl-native elfutils-native kmod-native"

DTB = "sun50i-a133-flsun-speeder-pad.dtb"
KMAKE = 'make -C ${S} O=${B}/k ARCH=arm64 CROSS_COMPILE=${A64CROSS} HOSTPKG_CONFIG=pkg-config-native ${A64_HOST_MAKE}'
# The modules build.sh keeps (with what they need); the rest is built in
KMODS = "(brcm80211/brcmfmac/(brcmfmac|cyw/brcmfmac-cyw|wcc/brcmfmac-wcc|bca/brcmfmac-bca)|bluetooth/(hci_uart|btbcm)|sound/soc/sunxi/sun4i-codec|dma/sun6i-dma)\.ko:"

do_configure[cleandirs] = "${B}"
do_configure() {
	a64_env
	gzip -dc ${UNPACKDIR}/kiln/flsunv400/linux/logo_linux_clut224.ppm.gz > ${S}/drivers/video/logo/logo_linux_clut224.ppm
	${KMAKE} flsun_speeder_pad_defconfig
}
do_compile() {
	a64_env
	export KBUILD_BUILD_TIMESTAMP="$(date -u -d @${KILN_V400_KERNEL_EPOCH})"
	export KBUILD_BUILD_USER=kiln KBUILD_BUILD_HOST=kiln
	${KMAKE} ${PARALLEL_MAKE} Image dtbs modules
	R=$(cat ${B}/k/include/config/kernel.release)
	rm -rf ${B}/mods ${B}/pkg ${B}/out && mkdir -p ${B}/out
	${KMAKE} INSTALL_MOD_PATH=${B}/mods INSTALL_MOD_STRIP=1 DEPMOD=$(command -v depmod) modules_install
	A=${B}/mods/lib/modules/$R P=${B}/pkg/lib/modules/$R
	need=$(grep -E '${KMODS}' $A/modules.dep | tr ' :' '\n\n' | grep '\.ko' | sort -u)
	for m in brcmfmac hci_uart sun4i-codec sun6i-dma; do
		echo "$need" | grep -q "/$m\.ko" || bbfatal "no module $m"
	done
	for f in $need; do install -D -m 0644 $A/$f $P/$f; done
	cp $A/modules.order $A/modules.builtin* $P/
	depmod -b ${B}/pkg $R
	cp ${B}/k/arch/arm64/boot/Image ${B}/k/arch/arm64/boot/dts/allwinner/${DTB} ${B}/out/
	echo $R > ${B}/out/kernel.release
	tar -C ${B}/pkg --sort=name --owner=0 --group=0 --numeric-owner \
		--mtime=@${KILN_V400_KERNEL_EPOCH} -cf - lib | gzip -9n > ${B}/out/modules.tar.gz
}
do_install() {
	install -d ${D}/boot
	install -m 0644 ${B}/out/Image ${B}/out/${DTB} ${B}/out/kernel.release ${D}/boot/
	cp -R --no-preserve=ownership ${B}/pkg/lib ${D}/
}
do_deploy() {
	rm -rf ${DEPLOYDIR}/flsunv400-kernel
	cp -R ${B}/out ${DEPLOYDIR}/flsunv400-kernel
}
addtask deploy after do_compile before do_build

FILES:${PN} = "/boot /lib/modules"
# AArch64 code in a 32-bit system's package: OE's strip, debug split and
# dependency tools are the wrong architecture's (the modules are stripped)
INSANE_SKIP:${PN} = "arch"
# A build path in the kernel is a warning, as the check has not run on one yet
ERROR_QA:remove = "buildpaths"
WARN_QA:append = " buildpaths"
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
INHIBIT_SYSROOT_STRIP = "1"
SKIP_FILEDEPS = "1"
EXCLUDE_FROM_SHLIBS = "1"
SYSROOT_DIRS = ""
