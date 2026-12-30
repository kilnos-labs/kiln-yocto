SUMMARY = "Snapmaker U1 boot layer: data partitions, board power, watchdog, slot confirmation (package/snapmakeru1-system)"
inherit kiln-src python3native
# The package folder, and what kiln_device.py needs to read [boot] confirm
SRC_URI = "file://snapmakeru1-system/ \
           file://buildroot/board/common/kiln_device.py \
           file://buildroot/board/${KILN_PRINTER}/device.toml \
           file://klipper/common/features.toml \
           file://buildroot/platform/rk3562/"
P_ = "${S}/snapmakeru1-system"
do_install() {
	cp -R --no-preserve=ownership ${P_}/rootfs/. ${D}/
	chmod 0755 ${D}${bindir}/* ${D}${sysconfdir}/init.d/* ${D}/usr/lib/kiln/console-getty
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
RDEPENDS:${PN} = "busybox e2fsprogs-e2fsck python3-core kiln-system"
