SUMMARY = "Neptune 4 Max boot layer: preinit, A/B state, watchdog, health-gated confirmation (package/neptune4max-system)"
inherit kiln-src python3native
# The package folder (rootfs/ and health.conf), and what kiln_device.py needs
# to read [boot] confirm: the device.toml, the feature registry and the
# [soc] platform's folder (as in flashforge-x2600.bb)
SRC_URI = "file://neptune4max-system/ \
           file://buildroot/board/common/kiln_device.py \
           file://buildroot/board/${KILN_PRINTER}/device.toml \
           file://klipper/common/features.toml \
           file://buildroot/platform/rk3328/"
P_ = "${S}/neptune4max-system"
R_ = "${P_}/rootfs"
do_install() {
	cp -R --no-preserve=ownership ${R_}/. ${D}/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
	# printer-health is kiln-system's /usr/libexec/kiln/printer-health
	# (Kiln's boot-health); the old /usr/libexec/neptune copy is gone
	chmod 0755 ${D}/sbin/neptune-preinit ${D}/usr/bin/neptune-bootstate ${D}/usr/bin/neptune-update \
		${D}/usr/bin/neptune-recovery-update ${D}/usr/bin/neptune-cpu-tune ${D}/usr/bin/supervisorctl \
		${D}/usr/sbin/neptune-service ${D}/usr/lib/neptune/console-getty \
		${D}/usr/libexec/neptune/fat-swap ${D}/usr/libexec/neptune/board-notes
	for s in S01neptune S20neptune-spidev S39neptune-wifi S45neptune-ssh S55klipper-mcu \
			S71neptune-display S98printer-health S99neptune-boot-ok S99neptune-recovery-update; do
		chmod 0755 ${D}${sysconfdir}/init.d/$s
	done
	chmod 0440 ${D}${sysconfdir}/sudoers.d/neptune-printer
	# NEPTUNE4MAX_SYSTEM_INSTALL_HEALTH_CONF: CONFIRM from the device.toml
	# ([boot] confirm), then health.conf, into /etc/kiln/health.conf. With
	# "printer-stack" S98printer-health confirms the boot (S99neptune-boot-ok
	# skips); with "ssh" S99neptune-boot-ok confirms it
	[ -f ${P_}/health.conf ] || bbfatal "neptune4max-system/health.conf missing (Kiln before boot-health?)"
	cf=$(${PYTHON} ${S}/buildroot/board/common/kiln_device.py get \
		${S}/buildroot/board/${KILN_PRINTER}/device.toml confirm)
	case "$cf" in ssh|printer-stack) ;; *) bbfatal "device.toml [boot] confirm: '$cf'" ;; esac
	mkdir -p ${D}${sysconfdir}/kiln
	{ printf "# %s's (board/%s/device.toml [boot] confirm)\nCONFIRM=%s\n" \
		${KILN_PRINTER} ${KILN_PRINTER} "$cf" && cat ${P_}/health.conf; } \
		> ${D}${sysconfdir}/kiln/health.conf
	rm -f ${D}${sysconfdir}/neptune/confirm-by-printer-stack
	if [ "$cf" = printer-stack ]; then
		touch ${D}${sysconfdir}/neptune/confirm-by-printer-stack
	fi
}
FILES:${PN} = "/"
# health.conf comes from the printer's device.toml
PACKAGE_ARCH = "${MACHINE_ARCH}"
# S98printer-health runs kiln-system's /usr/libexec/kiln/printer-health
RDEPENDS:${PN} = "busybox util-linux-sfdisk util-linux-partx e2fsprogs-e2fsck e2fsprogs-resize2fs python3-core kiln-system"
