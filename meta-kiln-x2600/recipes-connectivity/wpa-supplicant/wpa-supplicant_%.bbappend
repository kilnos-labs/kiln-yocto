# wpa_supplicant as Kiln's Buildroot builds it for the X2600 printers (the
# AD5X's options, the Creator 5's defconfigs have the same): its whole
# .config (files/wpa_supplicant-ad5x[-recovery].config, copied from
# Buildroot's build), not OE's (upstream's defconfig: EAP, WPS, P2P,
# mesh, ...).
# - system image: OpenSSL (OE's PACKAGECONFIG), the D-Bus control interface
#   NetworkManager talks to, readline for wpa_cli
# - recovery OS (multiconfig <machine>-recovery): internal TLS, no D-Bus
#   (PACKAGECONFIG = "" there: no OpenSSL in the recovery)
# One value for the tune, :x2600 on every line: one package for all X2600
# printers, nothing changed for another machine that has this layer
KILN_WPA_CONFIG:x2600 = "wpa_supplicant-ad5x${@'-recovery' if d.getVar('KILN_VARIANT') == 'recovery' else ''}.config"
FILESEXTRAPATHS:prepend:x2600 := "${THISDIR}/files:"
SRC_URI:append:x2600 = " file://${KILN_WPA_CONFIG}"
# CONFIG_READLINE (wpa_cli)
DEPENDS:append:x2600 = " readline"
do_configure:append:x2600() {
	cp ${UNPACKDIR}/${KILN_WPA_CONFIG} wpa_supplicant/.config
}
# Built without D-Bus: no D-Bus policy or activation files either (OE's
# do_install puts them in whatever the .config). With D-Bus: the policy
# where Buildroot's package/wpa_supplicant puts it (and Kiln's
# test_image.sh checks): /usr/share/dbus-1/system.d/wpa_supplicant.conf,
# not OE's /etc/dbus-1/system.d/dbus-wpa_supplicant.conf (same file)
do_install:append:x2600() {
	if grep -q '^CONFIG_CTRL_IFACE_DBUS_NEW=y' wpa_supplicant/.config; then
		install -d ${D}${datadir}/dbus-1/system.d
		mv ${D}${sysconfdir}/dbus-1/system.d/dbus-wpa_supplicant.conf \
			${D}${datadir}/dbus-1/system.d/wpa_supplicant.conf
		rmdir ${D}${sysconfdir}/dbus-1/system.d ${D}${sysconfdir}/dbus-1
	else
		rm -rf ${D}${sysconfdir}/dbus-1 ${D}${datadir}/dbus-1
	fi
}
FILES:${PN}:append:x2600 = " ${datadir}/dbus-1/system.d/wpa_supplicant.conf"
