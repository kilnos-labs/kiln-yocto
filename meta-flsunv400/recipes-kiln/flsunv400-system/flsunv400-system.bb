SUMMARY = "FLSUN V400 boot layer: slot state, trial watchdog, sound card, Bluetooth address, USB network (package/flsunv400-system)"
inherit kiln-src
SRC_URI = "file://flsunv400-system/"
P_ = "${S}/flsunv400-system"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	cp -R --no-preserve=ownership ${P_}/rootfs/. ${D}/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
	chmod 0755 ${D}${bindir}/* ${D}/usr/libexec/* ${D}${sysconfdir}/init.d/*
	ln -sf v400-slot.sh ${D}/usr/lib/kiln/flsun-board.sh
	ln -sf kiln-flsun-update ${D}${bindir}/kiln-v400-update
}
FILES:${PN} = "/"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsunv400"
RDEPENDS:${PN} = "busybox flsun-system python3-core alsa-utils-amixer alsa-utils-aplay bluez5"
