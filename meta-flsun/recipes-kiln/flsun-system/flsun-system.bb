SUMMARY = "FLSUN boot layer: the card's A/B slots, trial start, update into the other slot (package/flsun-system)"
inherit kiln-src python3native
# The package folder, and what kiln_device.py needs to read [boot] confirm
SRC_URI = "file://flsun-system/ \
           file://buildroot/board/common/kiln_device.py \
           file://buildroot/board/${KILN_PRINTER}/device.toml \
           file://klipper/common/features.toml \
           file://buildroot/platform/${KILN_FLSUN_PLATFORM}/"
P_ = "${S}/flsun-system"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	cp -R --no-preserve=ownership ${P_}/rootfs/. ${D}/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
	chmod 0755 ${D}${bindir}/kiln-flsun-update ${D}/usr/lib/kiln/device/os-update \
		${D}/usr/lib/kiln/device/mcu-flash ${D}/usr/lib/kiln/device/adxl-flash \
		${D}/usr/lib/kiln/card-gpt.py ${D}${sysconfdir}/init.d/*
	# FLSUN_SYSTEM_INSTALL_HEALTH_CONF
	cf=$(${PYTHON} ${S}/buildroot/board/common/kiln_device.py get \
		${S}/buildroot/board/${KILN_PRINTER}/device.toml confirm)
	case "$cf" in ssh|printer-stack) ;; *) bbfatal "device.toml [boot] confirm: '$cf'" ;; esac
	mkdir -p ${D}${sysconfdir}/kiln
	{ printf "# %s's (board/%s/device.toml [boot] confirm)\nCONFIRM=%s\n" \
		${KILN_PRINTER} ${KILN_PRINTER} "$cf" && cat ${P_}/health.conf; } \
		> ${D}${sysconfdir}/kiln/health.conf
}
FILES:${PN} = "/"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsun"
RDEPENDS:${PN} = "busybox e2fsprogs-e2fsck e2fsprogs-mke2fs python3-core kiln-system"
