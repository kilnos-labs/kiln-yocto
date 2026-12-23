# SWUpdate as the Kiln recovery OS runs it (package/kiln-recovery/swupdate/
# swupdate.config: mbedTLS, hash checks, raw and shell handlers, the Mongoose
# web server; no MTD, Lua, U-Boot, download or signing). meta-swupdate reads
# file://defconfig while parsing (DEPENDS, SWUPDATE_MONGOOSE), before
# KILN_SRC's files are unpacked, so the layer keeps a copy adapted to 2026.05
# (its header): do_configure stops the build when a line of Kiln's file is
# missing from it, and when the result has OpenSSL on.
FILESEXTRAPATHS:prepend:x2600 := "${THISDIR}/files:"
KILN_SWU_CONFIG = "${KILN_SRC}/buildroot/package/kiln-recovery/swupdate/swupdate.config"

do_configure:prepend:x2600() {
	grep -vE '^CONFIG_(CROSS_COMPILE|SYSROOT|EXTRA_CFLAGS|EXTRA_LDFLAGS|EXTRA_LDLIBS)=' ${KILN_SWU_CONFIG} |
	while IFS= read -r l; do
		grep -qxF -- "$l" ${UNPACKDIR}/defconfig ||
			bbfatal "meta-flashforge-x2600 swupdate defconfig lacks Kiln's line: $l"
	done
}
do_configure:append:x2600() {
	grep -qx 'CONFIG_SSL_IMPL_MBEDTLS=y' ${B}/.config && ! grep -q '^CONFIG_SSL_IMPL_OPENSSL=y' ${B}/.config ||
		bbfatal "swupdate .config: not mbedTLS only"
}
do_configure[file-checksums] += "${KILN_SWU_CONFIG}:True"

# Buildroot's SWUPDATE_WEBSERVER page folder (S70swupdate: -r /var/www/swupdate)
wwwdir:x2600 = "/var/www/swupdate"

# Kiln starts SWUpdate itself (kiln-recovery's S70swupdate, with the
# post-update hook and the web server's arguments); Buildroot's recovery
# removes S80swupdate and 90-start-progress the same way
INHIBIT_UPDATERCD_BBCLASS:x2600 = "1"
do_install:append:x2600() {
	rm -f ${D}${sysconfdir}/init.d/swupdate ${D}${libdir}/swupdate/conf.d/90-start-progress
	rmdir --ignore-fail-on-non-empty ${D}${sysconfdir}/init.d
}
