SUMMARY = "Neptune 4 Max boot layer: preinit, A/B state, watchdog, health-gated confirmation (package/neptune4max-system)"
inherit kiln-src
SRC_URI = "file://neptune4max-system/rootfs/"
R_ = "${S}/neptune4max-system/rootfs"
do_install() {
	cp -R --no-preserve=ownership ${R_}/. ${D}/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
	chmod 0755 ${D}/sbin/neptune-preinit ${D}/usr/bin/neptune-bootstate ${D}/usr/bin/neptune-update \
		${D}/usr/bin/neptune-recovery-update ${D}/usr/bin/neptune-cpu-tune ${D}/usr/bin/supervisorctl \
		${D}/usr/sbin/neptune-service ${D}/usr/lib/neptune/console-getty \
		${D}/usr/libexec/neptune/printer-health ${D}/usr/libexec/neptune/fat-swap \
		${D}/usr/libexec/neptune/board-notes
	for s in S01neptune S20neptune-spidev S39neptune-wifi S45neptune-ssh S55klipper-mcu \
			S71neptune-display S98printer-health S99neptune-boot-ok S99neptune-recovery-update; do
		chmod 0755 ${D}${sysconfdir}/init.d/$s
	done
	chmod 0440 ${D}${sysconfdir}/sudoers.d/neptune-printer
	# S98printer-health confirms the boot (S99neptune-boot-ok skips)
	touch ${D}${sysconfdir}/neptune/confirm-by-printer-stack
}
FILES:${PN} = "/"
RDEPENDS:${PN} = "busybox util-linux-sfdisk util-linux-partx e2fsprogs-e2fsck e2fsprogs-resize2fs python3-core"
