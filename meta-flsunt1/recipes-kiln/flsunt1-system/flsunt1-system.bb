SUMMARY = "FLSUN T1 boot layer: slot state, trial watchdog, Wi-Fi chip, splash, eMMC tools (package/flsunt1-system)"
inherit kiln-src
SRC_URI = "file://flsunt1-system/"
P_ = "${S}/flsunt1-system"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	cp -R --no-preserve=ownership ${P_}/rootfs/. ${D}/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
	chmod 0755 ${D}${bindir}/* ${D}${sysconfdir}/init.d/* \
		${D}/usr/lib/kiln/flsun-factory-write ${D}/usr/lib/kiln/emmc-gpt.py
	ln -sf t1-slot.sh ${D}/usr/lib/kiln/flsun-board.sh
	ln -sf kiln-flsun-update ${D}${bindir}/kiln-t1-update
}
FILES:${PN} = "/"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsunt1"
RDEPENDS:${PN} = "busybox flsun-system python3-core"
