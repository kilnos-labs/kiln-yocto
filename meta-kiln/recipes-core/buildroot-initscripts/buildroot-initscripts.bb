SUMMARY = "Buildroot 2026.02.3's own start scripts that Kiln OS's images run"
DESCRIPTION = "Kiln's rcS starts /etc/init.d/S??*. In the Buildroot images these come \
with Buildroot's packages (busybox, ifupdown-scripts, urandom-scripts, chrony, \
initscripts); OE's packages name their scripts differently, so they are installed \
here as Buildroot has them (files/, copied from Buildroot 2026.02.3)."
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0-or-later;md5=fed54355545ffd980b814dab4a3b312c"
SRC_URI = "file://S01seedrng file://S01syslogd file://S02klogd file://S02sysctl \
           file://S11modules file://S40network file://S49chronyd \
           file://S30dbus-daemon file://S45NetworkManager file://rcS file://rcK file://fstab \
           file://S10mdev file://S50crond file://mdev.conf file://S50dropbear file://cpio-init"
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

# dbus's and NetworkManager's scripts (Buildroot's package/dbus, package/network-manager)
PACKAGES =+ "${PN}-dbus ${PN}-networkmanager ${PN}-skel ${PN}-mdev ${PN}-dropbear"
do_install:append() {
	install -m 0755 ${S}/S30dbus-daemon ${D}${sysconfdir}/init.d/S30dbus-daemon
	install -m 0755 ${S}/S45NetworkManager ${D}${sysconfdir}/init.d/S45NetworkManager
	install -D -m 0644 ${S}/fstab ${D}${datadir}/buildroot-initscripts/fstab
	install -m 0755 ${S}/rcS ${S}/rcK ${D}${datadir}/buildroot-initscripts/
	install -D -m 0755 ${S}/cpio-init ${D}${datadir}/buildroot-initscripts/cpio-init
	install -m 0755 ${S}/S10mdev ${S}/S50crond ${S}/S50dropbear ${D}${sysconfdir}/init.d/
	install -m 0644 ${S}/mdev.conf ${D}${sysconfdir}/mdev.conf
}
FILES:${PN}-dbus = "${sysconfdir}/init.d/S30dbus-daemon"
RDEPENDS:${PN}-dbus = "dbus"
FILES:${PN}-networkmanager = "${sysconfdir}/init.d/S45NetworkManager"
RDEPENDS:${PN}-networkmanager = "networkmanager"
# Buildroot's rcS/rcK (package/initscripts), the skeleton's fstab and
# fs/cpio/init in ${datadir}/buildroot-initscripts: the images put them in
# place over BusyBox's (kiln_skel; the main image's overlay then replaces rcS); BusyBox's mdev and crond scripts and mdev.conf, and
# dropbear's S50dropbear (the recovery's; the main image's comes from Kiln's
# overlay)
FILES:${PN}-skel = "${datadir}/buildroot-initscripts"
FILES:${PN}-mdev = "${sysconfdir}/init.d/S10mdev ${sysconfdir}/mdev.conf"
# BusyBox's S50crond on its own: the AD5X recovery has crond but eudev, not mdev
PACKAGES =+ "${PN}-crond"
FILES:${PN}-crond = "${sysconfdir}/init.d/S50crond"
RDEPENDS:${PN}-mdev = "${PN}-crond"
FILES:${PN}-dropbear = "${sysconfdir}/init.d/S50dropbear"
RDEPENDS:${PN}-dropbear = "dropbear"
