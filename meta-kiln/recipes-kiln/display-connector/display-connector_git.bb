SUMMARY = "display_connector for the Neptune's TJC screen, with Kiln's kiln_screen (package/display-connector)"
HOMEPAGE = "https://github.com/OpenNeptune3D/display_connector"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=1ebbd3e34237af26da5dc08a4e440464"
PV = "0+git"
SRC_URI = "git://github.com/OpenNeptune3D/display_connector.git;protocol=https;nobranch=1 \
           file://display-connector/kiln_screen/;subdir=kiln"
# upstream main 2026-11-19; Kiln's patches for it (buildroot/patches/
# neptune4max/display-connector) from Kiln branch rc6-neptune d3b40fe7 on
SRCREV = "beff19fb73f12292e53a964d923c51749e636e38"
KILN_PATCH_PKG = "display-connector"
# Explicit: the Neptune's folder stays in when kiln-patches.bbclass's
# default becomes "shared". Written as the default is, unexpanded, so the
# task signatures stay the same (BitBake hashes the unexpanded value)
KILN_PATCH_DIRS = "shared ${KILN_PRINTER}"
inherit kiln-src kiln-patches python3native
S = "${UNPACKDIR}/${BP}"
KSCR = "${UNPACKDIR}/kiln/display-connector/kiln_screen"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	L=${D}/usr/lib/display_connector
	install -d $L/kiln_screen/static
	cp -R --no-preserve=ownership ${S}/display.py ${S}/src $L/
	install -m 0644 -t $L/kiln_screen ${KSCR}/*.py
	install -m 0644 -t $L/kiln_screen/static ${KSCR}/static/*
	${PYTHON} -m compileall -q -j0 --invalidation-mode unchecked-hash -s ${D} -p / $L
}
FILES:${PN} = "/usr/lib/display_connector"
RDEPENDS:${PN} = "python3-core python3-nextion python3-pyserial python3-pillow python3-numpy \
	python3-watchdog python3-aiohttp"
