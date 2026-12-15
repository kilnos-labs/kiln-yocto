# SWUpdate as the Kiln recovery OS runs it (package/kiln-recovery/swupdate/
# swupdate.config: mbedTLS, hash checks, raw and shell handlers, the Mongoose
# web server; no MTD, Lua, U-Boot, download or signing). meta-swupdate reads
# file://defconfig while parsing (DEPENDS, SWUPDATE_MONGOOSE), before
# KILN_SRC's files are unpacked, so the layer keeps a copy: do_configure
# stops the build when it differs from Kiln's.
FILESEXTRAPATHS:prepend:x2600 := "${THISDIR}/files:"
# Buildroot's SWUPDATE_WEBSERVER page folder (S70swupdate: -r /var/www/swupdate)
wwwdir:x2600 = "/var/www/swupdate"

do_configure:prepend:x2600() {
	cmp ${UNPACKDIR}/defconfig ${KILN_SRC}/buildroot/package/kiln-recovery/swupdate/swupdate.config ||
		bbfatal "meta-ad5x swupdate defconfig differs from Kiln's swupdate.config: copy it again"
}
do_configure[file-checksums] += "${KILN_SRC}/buildroot/package/kiln-recovery/swupdate/swupdate.config:True"

# Kiln starts SWUpdate itself (kiln-recovery's S70swupdate, with the
# post-update hook and the web server's arguments); Buildroot's recovery
# removes S80swupdate and 90-start-progress the same way
INHIBIT_UPDATERCD_BBCLASS:x2600 = "1"
do_install:append:x2600() {
	rm -f ${D}${sysconfdir}/init.d/swupdate ${D}${libdir}/swupdate/conf.d/90-start-progress
	rmdir --ignore-fail-on-non-empty ${D}${sysconfdir}/init.d
}
