SUMMARY = "Kiln OS start-up and services on every printer (package/kiln-system)"
inherit kiln-src
SRC_URI = "file://kiln-system/"
DEPENDS = "jpeg"
B = "${WORKDIR}/build"
P_ = "${S}/kiln-system"

do_compile() {
	# The touch screen in the browser (S65ad5x-screen, nginx /screen/)
	${CC} ${CFLAGS} -Wall -O2 -o ${B}/ad5x-fbstream ${P_}/src/ad5x-fbstream.c ${LDFLAGS} -ljpeg -lpthread
}

do_install() {
	install -D -m 0755 ${P_}/bin/ad5x-fb-show ${D}/usr/bin/ad5x-fb-show
	for f in network.sh ad5x_network.py printer.sh device.sh kiln-package.sh apps.sh \
			watchdog.conf plugin-root.sh logs.sh webui.sh rootpw.sh; do
		install -D -m 0644 ${P_}/lib/$f ${D}/usr/lib/ad5x/$f
	done
	install -D -m 0755 ${P_}/lib/network-event ${D}/usr/lib/ad5x/network-event
	for f in ad5x-moonraker-migrate ad5x-sound ad5x-umask ad5x-bootlog \
			ad5x-config-templates ad5x-clock ad5x-passwd; do
		install -D -m 0755 ${P_}/bin/$f ${D}/usr/bin/$f
	done
	install -D -m 0755 ${P_}/bin/ad5x-webui ${D}/usr/sbin/ad5x-webui
	install -D -m 0755 ${B}/ad5x-fbstream ${D}/usr/bin/ad5x-fbstream
	# Boot confirmation by the printer stack (S99ad5x-booted on the AD5X,
	# S98printer-health on the Neptune; Kiln's boot-health and later)
	if [ -f ${P_}/lib/printer-health ]; then
		install -D -m 0755 ${P_}/lib/printer-health ${D}/usr/libexec/kiln/printer-health
	fi
	# passwd runs ad5x-passwd (BusyBox's can't write the read-only /etc);
	# BusyBox's own link is replaced in the image (kiln-image.bbclass)
	install -D -m 0755 ${P_}/bin/passwd ${D}/usr/lib/kiln/passwd
	for f in ${P_}/init.d/S*; do
		install -D -m 0755 $f ${D}${sysconfdir}/init.d/$(basename $f)
	done
}
FILES:${PN} += "/usr/lib/ad5x /usr/lib/kiln /usr/libexec/kiln"
# printer-health: json, hashlib, shlex, socket, subprocess, urllib.request
RDEPENDS:${PN} = "busybox python3-core python3-json python3-crypt python3-shell python3-netclient"
