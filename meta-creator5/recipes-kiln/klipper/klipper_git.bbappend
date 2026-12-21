# The Creator 5's Klipper (klipper.mk with BR2_KILN_PRINTER creator5): the
# recipe's own do_install is klipper.mk's branch for every device but the
# AD5X (KLIPPER_INSTALL_DEVICE_CONFIG: klipper/creator5/*.cfg read-only in
# /usr/share/kiln/klipper/creator5, printer.cfg and unit.cfg as first-boot
# files in /usr/share/kiln/defaults/creator5, extras/*.py in klippy/extras;
# KLIPPER_INSTALL_KILN_CORE). What differs: BR2_GLOBAL_PATCH_DIR's
# patches/shared, then patches/creator5 (probe_eddy_current's sensor from
# another module, the GD32H7's MCU temperature calibration, trsync; Kiln
# c5-rc6 adds Kalico's limited_corexy)
KILN_PATCH_DIRS:creator5 = "shared creator5"

do_install:append:creator5() {
	# the Creator 5's modules went in with the recipe's device branch
	[ -f ${D}/usr/lib/klipper/klippy/extras/creator5_toolchange.py ] ||
		bbfatal "klipper: no creator5_toolchange.py from klipper/creator5/extras"
	[ -f ${D}/usr/share/kiln/defaults/creator5/printer.cfg ] ||
		bbfatal "klipper: no first-boot printer.cfg from klipper/creator5"
	# print.cfg's includes from /usr/share/ad5x/config (kiln-print.cfg,
	# kiln-tools.cfg from PR #125 on) are all installed
	for inc in $(sed -n 's|^\[include /usr/share/ad5x/config/\([^]]*\)\]$|\1|p' ${K}/creator5/print.cfg); do
		[ -f ${D}/usr/share/ad5x/config/$inc ] ||
			bbfatal "klipper: creator5/print.cfg includes $inc, not installed"
	done
}
# The content depends on the printer (KILN_PRINTER): one package per machine
PACKAGE_ARCH:creator5 = "${MACHINE_ARCH}"
