SUMMARY = "The recovery OS on Flashforge's X2600 printers (package/flashforge-x2600-recovery)"
DESCRIPTION = "The X2600's partitions, slots and boot flag (lib/recovery.sh), the slot B \
install script, booting the main OS, the eMMC restore, Kiln's boot loader's installer, \
Flashforge's update format (ad5x-ff-decrypt, mbedTLS), and the main OS's shared helpers, \
as flashforge-x2600-recovery.mk installs them. The AD5X's recovery carries no 6.6 \
(BR2_PACKAGE_AD5X_KERNEL66 off): no S00ad5x-recovery-kernel."
inherit kiln-src
SRC_URI = "file://buildroot/package/flashforge-x2600-recovery/ \
           file://buildroot/package/flashforge-x2600/ \
           file://buildroot/package/ad5x-system/bin/ad5x-stock-copy"
DEPENDS = "mbedtls"
P_ = "${S}/buildroot/package/flashforge-x2600-recovery"
F_ = "${S}/buildroot/package/flashforge-x2600"
do_configure[noexec] = "1"
do_compile() {
	${CC} ${CFLAGS} -Wall -O2 -o ${B}/ad5x-ff-decrypt ${P_}/src/ad5x-ff-decrypt.c ${LDFLAGS} -lmbedcrypto
}
do_install() {
	install -D -m 0755 ${B}/ad5x-ff-decrypt ${D}/usr/bin/ad5x-ff-decrypt
	install -D -m 0644 ${P_}/lib/recovery.sh ${D}/usr/lib/ad5x-recovery/recovery.sh
	install -D -m 0755 ${P_}/swupdate/ad5x-slot-b.sh ${D}/usr/lib/ad5x-recovery/ad5x-slot-b.sh
	for f in ${P_}/bin/*; do
		install -D -m 0755 $f ${D}/usr/bin/$(basename $f)
	done
	for f in ${P_}/init.d/S*; do
		install -D -m 0755 $f ${D}${sysconfdir}/init.d/$(basename $f)
	done
	install -D -m 0755 ${S}/buildroot/package/ad5x-system/bin/ad5x-stock-copy ${D}/usr/bin/ad5x-stock-copy
	for f in slot.sh stock-ifs.sh stock-boards.sh kernel.sh bootloader.sh memory.sh; do
		install -D -m 0644 ${F_}/lib/$f ${D}/usr/lib/ad5x/$f
	done
	# FLASHFORGE_X2600_INSTALL_VENDOR_SUPPORT
	install -D -m 0755 ${F_}/bin/ad5x-vendor ${D}/usr/bin/ad5x-vendor
	install -D -m 0755 ${F_}/lib/vendor-tool ${D}/usr/lib/ad5x/vendor-tool
	for t in cmd_gpio cmd_fb cmd_jpeg_display; do
		ln -sf ../lib/ad5x/vendor-tool ${D}/usr/bin/$t
	done
	install -D -m 0755 ${F_}/init.d/S06ad5x-modules ${D}${sysconfdir}/init.d/S06ad5x-modules
}
FILES:${PN} = "/usr/bin /usr/lib/ad5x /usr/lib/ad5x-recovery ${sysconfdir}/init.d"
# A printer's bbappend may add to it (the Creator 5: the 6.6's start, from its
# device.toml): one package per machine
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "ffx2600"
RDEPENDS:${PN} = "busybox kiln-recovery"
