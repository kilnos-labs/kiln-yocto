SUMMARY = "AIC8800D80 SDIO Wi-Fi driver for FLSUN T1 boards without the AP6212 (package/aic8800-sdio)"
DESCRIPTION = "The driver only: AIC's firmware for the chip has no licence to pass it on, the \
owner puts it on the card (docs/flsun/wifi.md in kiln-os). The modules go to \
/usr/lib/kiln/aic8800, not /lib/modules, so nothing loads them by itself: S36wifi does."
HOMEPAGE = "https://github.com/radxa-pkg/aic8800"
# MODULE_LICENSE("GPL") and Radxa's packaging
LICENSE = "GPL-2.0-or-later & GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://aic8800_fdrv/rwnx_main.c;beginline=1;endline=10;md5=ca251a784254f17794c6ee8790479700 \
	file://${COMMON_LICENSE_DIR}/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"
# The driver's folder alone (subpath): the repository has the firmware too,
# which mustn't get into the build nor into a release's source archives
AICDRV = "src/SDIO/driver_fw/driver/aic8800"
SRC_URI = "git://github.com/radxa-pkg/aic8800.git;protocol=https;nobranch=1;subpath=${AICDRV};destsuffix=${BP}"
SRCREV = "78d6075fd52e0fc5f774cdeb208b150ebb3a2c9e"
PV = "4.0+git"
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
COMPATIBLE_MACHINE = "flsunt1"
inherit module

do_configure:append() {
	# its own -j$(nproc) on top of the build's
	sed -i '/^MAKEFLAGS *+=-j/d' ${S}/Makefile
}
# aic8800-sdio.mk's build line, against the board's kernel
do_compile() {
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS
	oe_runmake -C ${STAGING_KERNEL_DIR} O=${STAGING_KERNEL_BUILDDIR} M=${S} \
		CC="${KERNEL_CC}" LD="${KERNEL_LD}" AR="${KERNEL_AR}" \
		CONFIG_AIC8800_BTLPM_SUPPORT= modules
}
do_install() {
	d=${D}/usr/lib/kiln/aic8800
	install -d $d
	for m in aic8800_bsp aic8800_fdrv; do
		${STRIP} --strip-debug -o $d/$m.ko ${S}/$m/$m.ko
		chmod 0644 $d/$m.ko
	done
	echo ${KERNEL_VERSION} > $d/kernel.release
	echo "radxa-pkg/aic8800 ${SRCREV} (aic8800d_linux_sdk_V4.0_2024_1119_06da8476)" > $d/VERSION
}
FILES:${PN} = "/usr/lib/kiln/aic8800"
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
