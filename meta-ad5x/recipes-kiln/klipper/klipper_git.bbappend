# The AD5X's Klipper files (package/klipper/klipper.mk, KLIPPER_AD5X_CONFIG):
# klipper/ad5x/ goes where the AD5X has always had it (ad5x.cfg and its
# parts read-only in /usr/share/ad5x/config, the first-boot printer.cfg,
# unit.cfg, local.cfg, plugins.cfg and macros in /usr/share/ad5x/defaults),
# and no /usr/share/kiln/klipper core (ad5x.cfg has [ad5x_plugins]). The
# recipe's own do_install is klipper.mk's branch for every other device.
do_install:append:ad5x() {
	d=${K}/ad5x
	rm -rf ${D}/usr/share/kiln
	install -d ${D}/usr/share/ad5x/config ${D}/usr/share/ad5x/defaults/macros
	for f in ad5x.cfg ifs.cfg generic-flashforge-ifs.cfg setup.cfg; do
		install -m 0644 $d/$f ${D}/usr/share/ad5x/config/$f
	done
	install -m 0644 ${K}/common/kiln-macros.cfg ${D}/usr/share/ad5x/config/kiln-macros.cfg
	for f in printer.cfg unit.cfg local.cfg plugins.cfg; do
		install -m 0644 $d/$f ${D}/usr/share/ad5x/defaults/$f
	done
	install -m 0644 -t ${D}/usr/share/ad5x/defaults/macros $d/macros/*.cfg
	# the AD5X's extras went in with the recipe's device branch
	[ -f ${D}/usr/lib/klipper/klippy/extras/ad5x_weight.py ] ||
		bbfatal "klipper: no ad5x_weight.py from klipper/ad5x/extras"
}
# The content depends on the printer (KILN_PRINTER): one package per machine
PACKAGE_ARCH:ad5x = "${MACHINE_ARCH}"
