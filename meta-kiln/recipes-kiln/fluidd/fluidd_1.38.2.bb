SUMMARY = "Fluidd web interface, the prebuilt release as Kiln pins it (package/fluidd/fluidd.mk)"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891"
SRC_URI = "https://github.com/fluidd-core/fluidd/releases/download/v${PV}/fluidd.zip;downloadfilename=fluidd-${PV}.zip;subdir=dist \
           file://common/web-trim.py"
SRC_URI[sha256sum] = "fe57a4a7cd22f6bd9d39922f0f8a5e26475d823bd1e5f0763186391587f49d2d"
FILESEXTRAPATHS:prepend := "${KILN_SRC}/buildroot/board:"
S = "${UNPACKDIR}"
inherit allarch python3native
DEPENDS = "unzip-native"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	install -d ${D}/usr/share
	cp -R --no-preserve=ownership ${S}/dist ${D}/usr/share/fluidd
	python3 -I ${UNPACKDIR}/common/web-trim.py ${D}/usr/share/fluidd
	chmod -R u=rwX,go=rX ${D}/usr/share/fluidd
}
FILES:${PN} = "/usr/share/fluidd"
