SUMMARY = "Flashforge X2600 printers' start-up on top of kiln-system (package/flashforge-x2600)"
DESCRIPTION = "Kiln's 6.6 started from the stock 5.10 (chainload), the A/B slots and \
try-once, Kiln's U-Boot's state, the RAM and memory mode, the stock kernel's vendor \
drivers, the recovery OS in slot A and updates through it, the small boards' IAP \
flasher and the main boards' ISP code. Installed as flashforge-x2600.mk does."
inherit kiln-src python3native
SRC_URI = "file://buildroot/package/flashforge-x2600/ \
           file://tools/ad5x_unit_cfg.py file://tools/flash_iap.py file://tools/mainboard_isp.py \
           file://buildroot/board/common/kiln_device.py \
           file://buildroot/board/${KILN_PRINTER}/device.toml \
           file://klipper/common/features.toml \
           file://buildroot/platform/x2600/"
# kiln_device.py checks the device.toml against the Kiln tree around it,
# found from its own place (the same layout under S): the feature registry
# klipper/common/features.toml and the [soc] platform's folder
# buildroot/platform/<platform>/ (x2600) next to board/. It reads nothing else
P_ = "${S}/buildroot/package/flashforge-x2600"
T_ = "${S}/tools"
do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
	install -D -m 0755 ${T_}/ad5x_unit_cfg.py ${D}/usr/bin/ad5x-unit-cfg
	install -D -m 0755 ${T_}/flash_iap.py ${D}/usr/bin/ad5x-flash-iap
	install -D -m 0644 ${T_}/mainboard_isp.py ${D}/usr/lib/ad5x/mainboard_isp.py
	for f in slot.sh stock-ifs.sh stock-boards.sh kernel.sh chainload.sh memory.sh uboot.sh bootloader.sh; do
		install -D -m 0644 ${P_}/lib/$f ${D}/usr/lib/ad5x/$f
	done
	# S00ad5x-kernel's settings from the printer's device.toml
	get="${PYTHON} ${S}/buildroot/board/common/kiln_device.py get ${S}/buildroot/board/${KILN_PRINTER}/device.toml"
	c=$($get chainload_cmdline)
	r=$($get vendor_kernel_runs_main)
	case "$c" in *\'*) bbfatal "chainload_cmdline: no ' in it" ;; esac
	printf "# %s's (board/%s/device.toml; S00ad5x-kernel)\nCHAINLOAD_CMDLINE='%s'\nSTOCK_RUNS_MAIN=%s\n" \
		${KILN_PRINTER} ${KILN_PRINTER} "$c" "$r" > ${D}/usr/lib/ad5x/chainload.conf
	# FLASHFORGE_X2600_INSTALL_HEALTH_CONF: when a start counts as working
	# (S99ad5x-booted, printer-health): CONFIRM from the device.toml, then
	# the platform's lib/health.conf. Main image only (not the recovery's)
	if [ -f ${P_}/lib/health.conf ]; then
		cf=$($get confirm)
		mkdir -p ${D}${sysconfdir}/kiln
		{ printf "# %s's (board/%s/device.toml [boot] confirm)\nCONFIRM=%s\n" \
			${KILN_PRINTER} ${KILN_PRINTER} "$cf" && cat ${P_}/lib/health.conf; } \
			> ${D}${sysconfdir}/kiln/health.conf
	fi
	install -D -m 0755 ${P_}/bin/ad5x-kernel ${D}/usr/bin/ad5x-kernel
	install -D -m 0755 ${P_}/bin/ad5x-memory ${D}/usr/sbin/ad5x-memory
	install -D -m 0755 ${P_}/bin/ad5x-update ${D}/usr/bin/ad5x-update
	install -D -m 0755 ${P_}/bin/ad5x-boot-recovery ${D}/usr/bin/ad5x-boot-recovery
	install -D -m 0755 ${P_}/bin/ad5x-bootloader-notice ${D}/usr/bin/ad5x-bootloader-notice
	# FLASHFORGE_X2600_INSTALL_VENDOR_SUPPORT (the recovery's recipe has the same)
	install -D -m 0755 ${P_}/bin/ad5x-vendor ${D}/usr/bin/ad5x-vendor
	install -D -m 0755 ${P_}/lib/vendor-tool ${D}/usr/lib/ad5x/vendor-tool
	for t in cmd_gpio cmd_fb cmd_jpeg_display; do
		ln -sf ../lib/ad5x/vendor-tool ${D}/usr/bin/$t
	done
	for f in ${P_}/init.d/S*; do
		install -D -m 0755 $f ${D}${sysconfdir}/init.d/$(basename $f)
	done
}
FILES:${PN} = "/usr/bin /usr/sbin /usr/lib/ad5x ${sysconfdir}/init.d ${sysconfdir}/kiln"
# chainload.conf comes from the printer's device.toml
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "ffx2600"
RDEPENDS:${PN} = "busybox kiln-system python3-core python3-pyserial"
