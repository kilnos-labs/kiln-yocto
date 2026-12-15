SUMMARY = "The Neptune 4 Max recovery's own files (package/neptune4max-recovery)"
SRC_URI = "file://neptune4max-recovery/"
inherit kiln-src allarch
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	P=${S}/neptune4max-recovery
	cp -R --no-preserve=ownership $P/common/rootfs/. ${D}/
	cp -R --no-preserve=ownership $P/rootfs/. ${D}/
	chmod 0755 ${D}/usr/bin/neptune-flash ${D}/usr/bin/neptune-boot-main \
		${D}/etc/init.d/S* ${D}/usr/share/udhcpc/neptune.script \
		${D}/usr/lib/neptune/network ${D}/usr/lib/neptune/console-getty \
		${D}/usr/lib/neptune/banner
	# The recovery's inittab replaces busybox-inittab's when the image is
	# made (kiln_recovery_rootfs), as an overlay would
	install -d ${D}${datadir}/neptune4max-recovery
	mv ${D}/etc/inittab ${D}${datadir}/neptune4max-recovery/inittab
}
FILES:${PN} = "/"
RDEPENDS:${PN} = "busybox"
