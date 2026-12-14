SUMMARY = "Moonraker API server with Kiln OS's patches and components"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=db95b6e40dc7d26d8308b6b7375637b6"
MOONRAKER_COMMIT = "73e8d797660c157ba5740820bef4238c5537e731"
MOONRAKER_DESCRIBE = "v0.11.0-11-g73e8d7976"
PV = "0.11.0+git11"
SRC_URI = "https://github.com/Arksine/moonraker/archive/${MOONRAKER_COMMIT}.tar.gz;downloadfilename=moonraker-${MOONRAKER_COMMIT}.tar.gz \
           file://moonraker/;subdir=kiln"
SRC_URI[sha256sum] = "daf364958a90432cdc92af2d9b4e3cf38358c75dabb5101b3c80a88b288a6265"
inherit kiln-src kiln-patches allarch
S = "${UNPACKDIR}/moonraker-${MOONRAKER_COMMIT}"
KILN_PATCH_PKG = "moonraker"
KILN_PATCH_DIRS = "shared"
M = "${UNPACKDIR}/kiln/moonraker"

do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
	install -d ${D}/usr/lib/moonraker
	cp -R --no-preserve=ownership ${S}/moonraker ${D}/usr/lib/moonraker/
	echo "${MOONRAKER_DESCRIBE}-ad5x" > ${D}/usr/lib/moonraker/moonraker/.version
	install -D -m 0644 ${M}/moonraker.conf ${D}/usr/share/ad5x/defaults/moonraker.conf
	install -D -m 0644 ${M}/moonraker-updates.conf ${D}/usr/share/ad5x/moonraker-updates.conf
	install -m 0644 ${M}/components/kiln_os.py ${M}/components/kiln_lanes.py ${D}/usr/lib/moonraker/moonraker/components/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
}
FILES:${PN} = "/usr/lib/moonraker /usr/share/ad5x"
RDEPENDS:${PN} = "python3-core python3-tornado python3-pillow python3-distro python3-jinja2 \
	python3-pyserial python3-dbus-fast python3-inotify-simple python3-libnacl python3-streaming-form-data \
	python3-sqlite3 python3-xml python3-asyncio python3-json python3-logging python3-compression \
	python3-netclient python3-netserver python3-email python3-html python3-unixadmin python3-ctypes \
	python3-mmap python3-shell python3-datetime python3-pkgutil python3-mime python3-codecs \
	python3-pickle python3-numbers python3-pprint python3-resource python3-zoneinfo python3-tomllib"
