SUMMARY = "The Flashforge AD5X's own start-up (package/ad5x-system)"
DESCRIPTION = "The eboard, the IFS, the boards' Klipper firmware and its flashing, the \
stock files' copy and restore, the TSC2007's touch units, as ad5x-system.mk installs them."
inherit kiln-src python3native
# The boards' firmware this image is tested against (klipper/mcu-dicts/FLASHED
# and FLASHED_IFS): read when the recipe is parsed
def kiln_flashed(d, name):
    import os
    f = os.path.join(d.getVar('KILN_SRC') or '', 'klipper/mcu-dicts', name)
    return open(f).read().strip() if os.path.isfile(f) else 'missing-' + name
KILN_AD5X_MCU_VERSION := "${@kiln_flashed(d, 'FLASHED')}"
KILN_AD5X_IFS_VERSION := "${@kiln_flashed(d, 'FLASHED_IFS')}"
SRC_URI = "file://buildroot/package/ad5x-system/ \
           file://tools/boot_eboard.py file://tools/mcu_version.py file://tools/flash_n32.py \
           file://tools/make_install_screens.py file://tools/make_logo.py \
           file://klipper/mcu-dicts/FLASHED file://klipper/mcu-dicts/FLASHED_IFS \
           file://klipper/mcu-firmware/${KILN_AD5X_MCU_VERSION}/ \
           file://klipper/mcu-firmware/${KILN_AD5X_IFS_VERSION}/"
# make_install_screens.py draws with Pillow and Noto Sans (the builder's
# Debian fonts, byte for byte: kiln-fonts-noto-native)
DEPENDS = "python3-pillow-native kiln-fonts-noto-native"
P_ = "${S}/buildroot/package/ad5x-system"
T_ = "${S}/tools"
do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
	install -D -m 0755 ${T_}/boot_eboard.py ${D}/usr/bin/boot_eboard
	install -D -m 0755 ${T_}/mcu_version.py ${D}/usr/bin/ad5x-mcu-version
	ln -sf ad5x-flash-iap ${D}/usr/bin/ad5x-flash-ifs
	ln -sf ad5x-flash-iap ${D}/usr/bin/ad5x-flash-eboard
	install -D -m 0755 ${T_}/flash_n32.py ${D}/usr/bin/ad5x-flash-n32
	for f in ad5x-mcu ad5x-fb-progress ad5x-touch-units ad5x-restore-stock ad5x-stock-copy; do
		install -D -m 0755 ${P_}/bin/$f ${D}/usr/bin/$f
	done
	install -D -m 0644 ${P_}/lib/printer-data.sh ${D}/usr/lib/ad5x/printer-data.sh
	install -D -m 0644 ${P_}/lib/board.sh ${D}/usr/lib/ad5x/board.sh
	for f in ${P_}/init.d/S*; do
		install -D -m 0755 $f ${D}${sysconfdir}/init.d/$(basename $f)
	done
	# AD5X_SYSTEM_INSTALL_MCU_FIRMWARE
	M=${S}/klipper/mcu-firmware/${KILN_AD5X_MCU_VERSION}
	I=${S}/klipper/mcu-firmware/${KILN_AD5X_IFS_VERSION}
	(cd $M && sha256sum -c --quiet SHA256SUMS)
	(cd $I && sha256sum -c --quiet SHA256SUMS)
	U=${D}/usr/share/ad5x/mcu
	install -d $U
	cp $M/mainboard.bin $M/eboard.hex $M/SHA256SUMS $U/
	cp $I/ifs.hex $U/
	cp $I/SHA256SUMS $U/SHA256SUMS.ifs
	echo ${KILN_AD5X_MCU_VERSION} > $U/VERSION
	echo ${KILN_AD5X_IFS_VERSION} > $U/IFS_VERSION
	chmod 0644 $U/*
	# The screens (make_logo.py looks for Noto Sans in /usr/share/fonts: the
	# native sysroot's copy instead, nothing from the build host)
	python3 -I -c '
import runpy, sys
tools, fonts, out = sys.argv[1:4]
sys.path.insert(0, tools)
import make_logo
make_logo.FONTS = fonts
sys.argv = [tools + "/make_install_screens.py", "--boards", out]
runpy.run_path(sys.argv[0], run_name="__main__")' \
		${T_} ${STAGING_DATADIR_NATIVE}/fonts/kiln-noto ${D}/usr/share/ad5x/screens > /dev/null
}
FILES:${PN} = "/usr/bin /usr/lib/ad5x /usr/share/ad5x ${sysconfdir}/init.d"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "ad5x"
RDEPENDS:${PN} = "busybox kiln-system flashforge-x2600 python3-core python3-pyserial"
