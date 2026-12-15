SUMMARY = "Buildroot 2026.02.3's own start scripts that Kiln OS's images run"
DESCRIPTION = "Kiln's rcS starts /etc/init.d/S??*. In the Buildroot images these come \
with Buildroot's packages (busybox, ifupdown-scripts, urandom-scripts, chrony, \
initscripts); OE's packages name their scripts differently, so they are installed \
here as Buildroot has them (files/, copied from Buildroot 2026.02.3)."
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0-or-later;md5=fed54355545ffd980b814dab4a3b312c"
SRC_URI = "file://S01seedrng file://S01syslogd file://S02klogd file://S02sysctl \
           file://S11modules file://S40network file://S49chronyd"
S = "${UNPACKDIR}"
inherit allarch
do_install() {
	install -d ${D}${sysconfdir}/init.d ${D}${sysconfdir}/network/if-up.d ${D}${sysconfdir}/network/if-down.d \
		${D}${sysconfdir}/network/if-pre-up.d ${D}${sysconfdir}/network/if-post-down.d
	for f in S01seedrng S01syslogd S02klogd S02sysctl S11modules S40network; do
		install -m 0755 ${S}/$f ${D}${sysconfdir}/init.d/$f
	done
}
# S49chronyd only with chrony
PACKAGES =+ "${PN}-chrony"
do_install:append() {
	install -m 0755 ${S}/S49chronyd ${D}${sysconfdir}/init.d/S49chronyd
}
FILES:${PN}-chrony = "${sysconfdir}/init.d/S49chronyd"
RDEPENDS:${PN}-chrony = "chrony"
RDEPENDS:${PN} = "busybox"
