# wpa_supplicant as Kiln's Buildroot builds it for the AD5X: its
# whole .config (files/wpa_supplicant-ad5x[-recovery].config, copied
# from Buildroot's build), not OE's (upstream's defconfig: EAP, WPS, P2P,
# mesh, ...).
# - system image: OpenSSL (OE's PACKAGECONFIG), the D-Bus control interface
#   NetworkManager talks to, readline for wpa_cli
# - recovery OS (multiconfig ad5x-recovery): internal TLS, no D-Bus
#   (PACKAGECONFIG = "" there: no OpenSSL in the recovery)
KILN_WPA_CONFIG ??= ""
KILN_WPA_CONFIG:ad5x = "wpa_supplicant-ad5x${@'-recovery' if d.getVar('KILN_VARIANT') == 'recovery' else ''}.config"
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI:append = "${@' file://' + d.getVar('KILN_WPA_CONFIG') if d.getVar('KILN_WPA_CONFIG') else ''}"
# CONFIG_READLINE (wpa_cli)
DEPENDS:append:ad5x = " readline"
do_configure:append() {
	if [ -n "${KILN_WPA_CONFIG}" ]; then
		cp ${UNPACKDIR}/${KILN_WPA_CONFIG} wpa_supplicant/.config
	fi
}
# Built without D-Bus: no D-Bus policy or activation files either (OE's
# do_install puts them in whatever the .config)
do_install:append() {
	if [ -n "${KILN_WPA_CONFIG}" ] && ! grep -q '^CONFIG_CTRL_IFACE_DBUS_NEW=y' wpa_supplicant/.config; then
		rm -rf ${D}${sysconfdir}/dbus-1 ${D}${datadir}/dbus-1
	fi
}
