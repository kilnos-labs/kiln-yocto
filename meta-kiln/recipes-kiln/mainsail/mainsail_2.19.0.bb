SUMMARY = "Mainsail web interface, the prebuilt release as Kiln pins it (package/mainsail/mainsail.mk)"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891"
SRC_URI = "https://github.com/mainsail-crew/mainsail/releases/download/v${PV}/mainsail.zip;downloadfilename=mainsail-${PV}.zip;subdir=dist \
           file://common/web-trim.py"
SRC_URI[sha256sum] = "c4d9d96f89851c6ae0709c2f20725447f3fe8c57cf193869b0083441bd93378a"
FILESEXTRAPATHS:prepend := "${KILN_SRC}/buildroot/board:"
S = "${UNPACKDIR}"
inherit allarch python3native
DEPENDS = "unzip-native"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	install -d ${D}/usr/share
	cp -R --no-preserve=ownership ${S}/dist ${D}/usr/share/mainsail
	python3 -I ${UNPACKDIR}/common/web-trim.py ${D}/usr/share/mainsail
	chmod -R u=rwX,go=rX ${D}/usr/share/mainsail
}
FILES:${PN} = "/usr/share/mainsail"
