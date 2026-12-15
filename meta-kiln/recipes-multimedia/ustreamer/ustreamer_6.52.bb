SUMMARY = "uStreamer, MJPEG video streamer (Buildroot 2026.02.3's package, with Kiln's patch)"
HOMEPAGE = "https://github.com/pikvm/ustreamer"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=d32239bcb673463ab874e80d47fae504"
SRC_URI = "git://github.com/pikvm/ustreamer.git;protocol=https;nobranch=1"
SRCREV = "29ee20e8647297c599b6b0ae71a615e78f25d00e"
KILN_PATCH_PKG = "ustreamer"
inherit kiln-patches pkgconfig
DEPENDS = "jpeg libevent libbsd"
# Buildroot's USTREAMER_MAKE_OPTS
EXTRA_OEMAKE = "CC='${CC}' CFLAGS='${CFLAGS}' LDFLAGS='${LDFLAGS}' WITH_PTHREAD_NP=1 WITH_SETPROCTITLE=1 HAS_PDEATHSIG=1"
do_compile() {
	oe_runmake
}
do_install() {
	install -D -m 0755 ${S}/ustreamer ${D}${bindir}/ustreamer
	install -D -m 0755 ${S}/ustreamer-dump ${D}${bindir}/ustreamer-dump
}
