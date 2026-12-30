SUMMARY = "Klipper firmware for the Snapmaker U1's main board and heads"
DESCRIPTION = "AT32F403A main board and AT32F415 heads, from the same Snapmaker source as the \
host's Klipper (klipper_%.bbappend), with the configs in it (lava/) and the compiler release \
Snapmaker's own builds name. u1-mcu (package/snapmakeru1-system) puts it on the boards when \
theirs doesn't fit."
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"
PV = "2.2.0"
# = klipper_%.bbappend's; the commit's date, UTC
SRCREV = "ec74215dee209a47fcde0f5db42894fd1d4f2532"
U1_MCU_DATE = "20261216030643"
ARMTC = "gcc-arm-none-eabi-10.3-2021.10"
SRC_URI = "git://github.com/Snapmaker/u1-klipper.git;protocol=https;nobranch=1;destsuffix=${BP} \
           https://developer.arm.com/-/media/Files/downloads/gnu-rm/10.3-2021.10/${ARMTC}-x86_64-linux.tar.bz2;name=armtc;subdir=armtc \
           file://snapmakeru1-system/mcu-compatible;subdir=kiln"
SRC_URI[armtc.sha256sum] = "97dbb4f019ad1650b732faffcc881689cedc14e2b7ee863d390e0a41ef16c9a3"
inherit kiln-src python3native
S = "${UNPACKDIR}/${BP}"
B = "${WORKDIR}/build"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "snapmakeru1"
# The toolchain runs on the build machine (an x86_64 release); the firmware
# is for the printer's boards, not for the image's CPU
INHIBIT_DEFAULT_DEPS = "1"

do_configure[noexec] = "1"
do_compile[cleandirs] = "${B}"
do_compile() {
	ARM=${UNPACKDIR}/armtc/${ARMTC}/bin/arm-none-eabi-
	# Klipper's own flags only (OE's are for the image's CPU)
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS CC CXX CPP LD AR AS NM OBJCOPY STRIP RANLIB
	# The published Kconfig lacks an option the configs set, so it would
	# drop the driver of one of head 0's two accelerometers. The file is
	# hidden from git: a changed tree puts the date and the host's name in
	# the version
	if ! grep -q 'config WANT_SC7A20' ${S}/src/Kconfig; then
		printf '\nconfig WANT_SC7A20\n    bool\n    depends on HAVE_GPIO_SPI\n    default y\n' >> ${S}/src/Kconfig
		git -C ${S} update-index --assume-unchanged src/Kconfig
	fi
	# The build part of the boards' USB product strings, by which u1-mcu
	# knows them: another source, config or compiler, another one
	echo ${SRCREV} ${ARMTC} > ${B}/inputs
	cat ${S}/lava/at32f403a_config ${S}/lava/at32f415_config ${S}/src/Kconfig >> ${B}/inputs
	id=$(sha1sum < ${B}/inputs | cut -c1-10)
	echo "${U1_MCU_DATE}-$id" > ${B}/VERSION
	for name in main head; do
		case $name in main) chip=at32f403a ;; head) chip=at32f415 ;; esac
		out=${B}/out-$name
		mkdir -p $out
		sed -e '/CONFIG_USB_PRODUCT_SUFFIX/d' ${S}/lava/${chip}_config > $out/config
		echo "CONFIG_USB_PRODUCT_SUFFIX=\"-$(cat ${B}/VERSION)\"" >> $out/config
		make -C ${S} PYTHON=python3 KCONFIG_CONFIG=$out/config OUT=$out/ CROSS_PREFIX=$ARM olddefconfig
		grep -qx "CONFIG_USB_PRODUCT_SUFFIX=\"-$(cat ${B}/VERSION)\"" $out/config
		# every other line of Snapmaker's config is still there
		grep '^CONFIG_' ${S}/lava/${chip}_config | grep -v USB_PRODUCT_SUFFIX > ${B}/want
		if grep -vxF -f $out/config ${B}/want; then
			bbfatal "$name: these lines of ${chip}_config are gone"
		fi
		make -C ${S} ${PARALLEL_MAKE} PYTHON=python3 KCONFIG_CONFIG=$out/config OUT=$out/ CROSS_PREFIX=$ARM
		cp $out/klipper.bin ${B}/$name.bin
		python3 -c 'import json, sys; v = json.load(open(sys.argv[1]))["version"]; print("version", v); sys.exit("-" in v)' $out/klipper.dict
	done
}
do_install() {
	d=${D}${datadir}/kiln/mcu/snapmakeru1
	install -d $d
	install -m 0644 ${B}/main.bin ${B}/head.bin ${B}/VERSION $d/
	install -m 0644 ${UNPACKDIR}/kiln/snapmakeru1-system/mcu-compatible $d/COMPATIBLE
}
FILES:${PN} = "${datadir}/kiln/mcu"
