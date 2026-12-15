SUMMARY = "Buildroot's skeleton users: /etc/passwd, /etc/group, /etc/shadow"
DESCRIPTION = "The three files of Buildroot's system/skeleton as the AD5X recovery OS \
has them (root with an empty password, which board/common/root-default.sh then sets \
to Kiln's default hash; no other logins). OE's base-passwd writes /etc/passwd and \
/etc/group only when missing and leaves /etc/shadow to shadow's pwconv, which an \
image without shadow never runs."
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0-or-later;md5=fed54355545ffd980b814dab4a3b312c"
SRC_URI = "file://passwd file://group file://shadow"
S = "${UNPACKDIR}"
inherit allarch
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	install -d ${D}${sysconfdir}
	install -m 0644 ${S}/passwd ${S}/group ${D}${sysconfdir}/
	install -m 0600 ${S}/shadow ${D}${sysconfdir}/shadow
}
FILES:${PN} = "${sysconfdir}/passwd ${sysconfdir}/group ${sysconfdir}/shadow"
