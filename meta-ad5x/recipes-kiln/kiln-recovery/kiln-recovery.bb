SUMMARY = "The recovery OS every Kiln printer shares (package/kiln-recovery)"
DESCRIPTION = "Installing updates (SWUpdate, ad5x-swu-apply, .zip to .swu), the start-up's \
automatic install, backup to a USB stick, status, the USB rescue hook, /data, the touch \
UI's start; plus the main OS's files the recovery shares (network, watchdog, the update \
package's device check, the clock, root's password on /data), as kiln-recovery.mk installs them."
inherit kiln-src allarch
SRC_URI = "file://buildroot/package/kiln-recovery/ file://buildroot/package/kiln-system/"
P_ = "${S}/buildroot/package/kiln-recovery"
K_ = "${S}/buildroot/package/kiln-system"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	install -D -m 0755 ${P_}/lib/swu-postupdate ${D}/usr/lib/ad5x-recovery/swu-postupdate
	install -D -m 0755 ${P_}/swupdate/mk-sw-description.sh ${D}/usr/lib/ad5x-recovery/mk-sw-description.sh
	for f in ${P_}/bin/*; do
		install -D -m 0755 $f ${D}/usr/bin/$(basename $f)
	done
	for f in ${P_}/init.d/S*; do
		install -D -m 0755 $f ${D}${sysconfdir}/init.d/$(basename $f)
	done
	for f in kiln-package.sh network.sh watchdog.conf; do
		install -D -m 0644 ${K_}/lib/$f ${D}/usr/lib/ad5x/$f
	done
	# KILN_SYSTEM_INSTALL_CLOCK, KILN_SYSTEM_INSTALL_ROOT_PASSWORD
	install -D -m 0755 ${K_}/bin/ad5x-clock ${D}/usr/bin/ad5x-clock
	install -D -m 0644 ${K_}/lib/rootpw.sh ${D}/usr/lib/ad5x/rootpw.sh
	install -D -m 0755 ${K_}/bin/ad5x-passwd ${D}/usr/bin/ad5x-passwd
	# passwd runs ad5x-passwd: BusyBox's link is replaced in the image
	# (kiln-image-ad5x-recovery's kiln_passwd, KILN_SYSTEM_PASSWD_LAST)
	install -D -m 0755 ${K_}/bin/passwd ${D}/usr/lib/kiln/passwd
	for s in S05ad5x-watchdog S41ad5x-eth S42ad5x-wifi; do
		install -D -m 0755 ${K_}/init.d/$s ${D}${sysconfdir}/init.d/$s
	done
}
FILES:${PN} = "/usr/bin /usr/lib/ad5x /usr/lib/ad5x-recovery /usr/lib/kiln ${sysconfdir}/init.d"
RDEPENDS:${PN} = "busybox"
