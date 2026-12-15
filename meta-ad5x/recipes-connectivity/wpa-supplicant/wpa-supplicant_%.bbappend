# The recovery OS's wpa_supplicant as Buildroot builds it (multiconfig
# ad5x-recovery sets KILN_WPA_CONFIG): its whole .config, internal TLS
# instead of OpenSSL (OpenSSL's 6 MB are in no other recovery program), no
# D-Bus interface (no dbus-daemon in the recovery). The system image keeps
# OE's build (OpenSSL, as Buildroot's system image).
KILN_WPA_CONFIG ??= ""
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI:append = "${@' file://' + d.getVar('KILN_WPA_CONFIG') if d.getVar('KILN_WPA_CONFIG') else ''}"
do_configure:append() {
	if [ -n "${KILN_WPA_CONFIG}" ]; then
		cp ${UNPACKDIR}/${KILN_WPA_CONFIG} wpa_supplicant/.config
	fi
}
# Built without D-Bus: no D-Bus policy or activation files either (OE's
# do_install puts them in whatever the .config)
do_install:append() {
	if [ -n "${KILN_WPA_CONFIG}" ]; then
		rm -rf ${D}${sysconfdir}/dbus-1 ${D}${datadir}/dbus-1
	fi
}
