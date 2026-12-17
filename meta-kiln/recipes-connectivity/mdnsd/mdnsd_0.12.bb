SUMMARY = "Small mDNS-SD daemon (Buildroot 2026.02.3's package, the recovery's)"
HOMEPAGE = "https://github.com/troglobit/mdnsd"
LICENSE = "BSD-3-Clause"
LIC_FILES_CHKSUM = "file://LICENSE;md5=564605c2e20a8e0cecde8071b3e67c16"
SRC_URI = "https://github.com/troglobit/mdnsd/releases/download/v${PV}/mdnsd-${PV}.tar.gz \
           file://S50mdnsd file://ssh.service"
SRC_URI[sha256sum] = "1af8742ab82a0af88d99d0b15508358ad4305879ab039631bea889138f5c87e8"
inherit autotools pkgconfig
EXTRA_OECONF = "--without-mquery --without-systemd"
do_install:append() {
	install -D -m 0755 ${UNPACKDIR}/S50mdnsd ${D}${sysconfdir}/init.d/S50mdnsd
	install -D -m 0644 ${UNPACKDIR}/ssh.service ${D}${sysconfdir}/mdns.d/ssh.service
}
