SUMMARY = "uStreamer, MJPEG video streamer, with Kiln's patch (Buildroot 2026.02.3 has 6.52)"
HOMEPAGE = "https://github.com/pikvm/ustreamer"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=d32239bcb673463ab874e80d47fae504"
SRC_URI = "git://github.com/pikvm/ustreamer.git;protocol=https;nobranch=1"
# v6.67 (2026-09-17): the tag's commit; Kiln's patch applies (offset only)
SRCREV = "0e64f1fedab4030c7bf58a287c462e21919c1d48"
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
