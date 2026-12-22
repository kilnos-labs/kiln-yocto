SUMMARY = "Klipper host (klippy) with Kiln OS's patches, extras and configs"
HOMEPAGE = "https://www.klipper3d.org/"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"

# package/klipper/klipper.mk: KLIPPER_VERSION and its sha256
# KLIPPER_COMMIT, KLIPPER_DESCRIBE: meta-kiln conf/distro/include/kiln-pins.inc
PV = "0.14.0+git17"
SRC_URI = "git://github.com/Klipper3d/klipper.git;protocol=https;nobranch=1 \
           file://klipper/;subdir=kiln"
SRCREV = "${KLIPPER_COMMIT}"
KILN_PATCH_PKG = "klipper"
inherit kiln-src kiln-patches python3native
S = "${UNPACKDIR}/${BP}"
KILN_PATCH_DIRS = "shared"

KLIPPER_DEVICE = "${KILN_PRINTER}"
K = "${UNPACKDIR}/kiln/klipper"

do_compile() {
	cd ${S}/klippy/chelper
	files=$(${PYTHON} -c 'import ast; t = ast.parse(open("__init__.py").read()); print(" ".join(next(ast.literal_eval(n.value) for n in t.body if isinstance(n, ast.Assign) and getattr(n.targets[0], "id", "") == "SOURCE_FILES")))')
	${CC} ${CFLAGS} -Wall -O2 -shared -fPIC -flto -fwhole-program -fno-use-linker-plugin ${LDFLAGS} -o c_helper.so $files
}

do_install() {
	L=${D}/usr/lib/klipper
	install -d $L ${D}/usr/share/ad5x ${D}/usr/share/kiln/klipper
	cp -R --no-preserve=ownership ${S}/klippy $L/
	echo "${KLIPPER_DESCRIBE}-ad5x" > $L/klippy/.version
	install -m 0644 -t $L/klippy/extras ${K}/common/extras/*.py
	cp -R --no-preserve=ownership ${S}/config $L/
	install -d $L/docs && cp --no-preserve=ownership ${S}/docs/*.md $L/docs/
	# KLIPPER_INSTALL_KILN
	install -D -m 0644 ${K}/common/kiln-print.cfg ${D}/usr/share/ad5x/config/kiln-print.cfg
	# Hotend temperatures for printers with more than one hotend
	# ([kiln_tools]; the Creator 5's print.cfg includes it). In the Kiln
	# tree from PR #125 on; an older KILN_SRC has none
	if [ -f ${K}/common/kiln-tools.cfg ]; then
		install -D -m 0644 ${K}/common/kiln-tools.cfg ${D}/usr/share/ad5x/config/kiln-tools.cfg
	fi
	install -d ${D}/usr/share/ad5x/plugins ${D}/usr/share/ad5x/sounds
	cp -R --no-preserve=ownership ${K}/plugins/. ${D}/usr/share/ad5x/plugins/
	chmod -R u=rwX,go=rX ${D}/usr/share/ad5x/plugins
	cp ${K}/sounds/*.mid ${D}/usr/share/ad5x/sounds/
	install -m 0644 ${K}/plugin-catalog.json ${K}/catalog-key.json ${D}/usr/share/ad5x/
	# KLIPPER_INSTALL_DEVICE_CONFIG (a printer other than the AD5X)
	d=${K}/${KLIPPER_DEVICE}
	if [ -d $d ]; then
		for f in $d/*.cfg; do
			[ -f $f ] || continue
			case ${f##*/} in
			printer.cfg|unit.cfg) install -D -m 0644 $f ${D}/usr/share/kiln/defaults/${KLIPPER_DEVICE}/${f##*/} ;;
			*) install -D -m 0644 $f ${D}/usr/share/kiln/klipper/${KLIPPER_DEVICE}/${f##*/} ;;
			esac
		done
		for f in $d/extras/*.py; do
			[ -f $f ] && install -m 0644 $f $L/klippy/extras/
		done
	fi
	# KLIPPER_INSTALL_KILN_CORE
	install -m 0644 ${K}/common/kiln.cfg ${K}/common/kiln-macros.cfg ${D}/usr/share/kiln/klipper/
	# The image compiles the .pyc (kiln-image.bbclass runs Kiln's post-build)
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
}
FILES:${PN} = "/usr/lib/klipper /usr/share/ad5x /usr/share/kiln"
# The content depends on the printer (KILN_PRINTER): one package per machine
PACKAGE_ARCH = "${MACHINE_ARCH}"
RDEPENDS:${PN} = "python3-core python3-cffi python3-greenlet python3-jinja2 python3-markupsafe \
	python3-pyserial python3-numpy python3-can python3-ctypes python3-json python3-logging \
	python3-math python3-io python3-threading python3-multiprocessing python3-compression \
	python3-shell python3-datetime python3-unixadmin python3-fcntl python3-pkgutil python3-difflib \
	python3-xml python3-stringold python3-pickle python3-numbers python3-pprint python3-codecs \
	python3-resource python3-syslog python3-statistics"
