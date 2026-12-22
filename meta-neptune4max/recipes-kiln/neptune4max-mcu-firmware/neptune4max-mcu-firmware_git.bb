SUMMARY = "The Neptune 4 Max's Klipper MCU firmware (package/neptune4max-mcu-firmware)"
DESCRIPTION = "stm32f401 mainboard, the Eddy's rp2040 and the host MCU (klipper_mcu), \
from the same Klipper commit as the host, with the Arm GNU toolchain Buildroot uses \
(arm-gnu-toolchain 13.2.rel1, prebuilt)."
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"
# KLIPPER_COMMIT, KLIPPER_DESCRIBE: meta-kiln conf/distro/include/kiln-pins.inc
PV = "0.14.0+git17"
ARMTC = "arm-gnu-toolchain-13.2.Rel1-x86_64-arm-none-eabi"
SRC_URI = "git://github.com/Klipper3d/klipper.git;protocol=https;nobranch=1;destsuffix=${BP} \
           https://developer.arm.com/-/media/Files/downloads/gnu/13.2.rel1/binrel/arm-gnu-toolchain-13.2.rel1-x86_64-arm-none-eabi.tar.xz;name=armtc;subdir=armtc \
           file://neptune4max-mcu-firmware/;subdir=kiln"
SRC_URI[armtc.sha256sum] = "6cd1bbc1d9ae57312bcd169ae283153a9572bd6a8e4eeae2fedfbc33b115fdbb"
SRCREV = "${KLIPPER_COMMIT}"
KILN_PATCH_PKG = "neptune4max-mcu-firmware"
# Explicit: the Neptune's folder stays in when kiln-patches.bbclass's
# default becomes "shared". Written as the default is, unexpanded, so the
# task signatures stay the same (BitBake hashes the unexpanded value)
KILN_PATCH_DIRS = "shared ${KILN_PRINTER}"
inherit kiln-src kiln-patches python3native pkgconfig
S = "${UNPACKDIR}/${BP}"
DEPENDS = "libusb1"
P_ = "${UNPACKDIR}/kiln/neptune4max-mcu-firmware"
FW = "${B}/neptune-firmware"
B = "${WORKDIR}/build"
# Only the x86_64 host toolchain is pinned here (Buildroot has both)
COMPATIBLE_HOST = "aarch64.*-linux"

do_configure[noexec] = "1"
kiln_mcu_build() {
	name=$1 cfg=$2; shift 2
	rm -rf ${B}/out-$name && mkdir -p ${B}/out-$name
	cp ${P_}/$cfg ${B}/out-$name/config
	make -C ${S} PYTHON=python3 KCONFIG_CONFIG=${B}/out-$name/config OUT=${B}/out-$name/ "$@" olddefconfig
	make -C ${S} ${PARALLEL_MAKE} PYTHON=python3 KCONFIG_CONFIG=${B}/out-$name/config OUT=${B}/out-$name/ "$@"
}
do_compile() {
	ARM=$(ls -d ${UNPACKDIR}/armtc/arm-gnu-toolchain-*)/bin/arm-none-eabi-
	echo "${KLIPPER_DESCRIBE}-kiln" > ${S}/klippy/.version
	# Klipper's own flags only (OE's CFLAGS are for the target CPU)
	unset CFLAGS LDFLAGS CPPFLAGS
	kiln_mcu_build stm32f401 stm32f401.config CROSS_PREFIX=$ARM
	kiln_mcu_build eddy-rp2040 eddy-rp2040.config CROSS_PREFIX=$ARM
	kiln_mcu_build host-mcu host-mcu.config CROSS_PREFIX=${TARGET_PREFIX} CC="${CC} ${DEBUG_PREFIX_MAP} ${TARGET_LDFLAGS}"
	grep -qx 'CONFIG_FLASH_APPLICATION_ADDRESS=0x8008000' ${B}/out-stm32f401/config
	grep -qx 'CONFIG_STM32_DFU_ROM_ADDRESS=0x1fff0000' ${B}/out-stm32f401/config
	make -C ${S}/lib/rp2040_flash clean
	make -C ${S}/lib/rp2040_flash CC="${CC} ${DEBUG_PREFIX_MAP}" LDFLAGS="${TARGET_LDFLAGS}" \
		LIBS="$(pkg-config libusb-1.0 --libs)" \
		INCLUDE_DIRS="-I../pico-sdk/ $(pkg-config libusb-1.0 --cflags)"
	rm -rf ${FW}
	mkdir -p ${FW}/stm32f401 ${FW}/eddy-rp2040 ${FW}/host-mcu
	cp ${B}/out-stm32f401/klipper.bin ${FW}/stm32f401/klipper.bin
	cp ${B}/out-stm32f401/klipper.bin ${FW}/stm32f401/elegoo_k1.bin
	cp ${B}/out-stm32f401/klipper.bin ${FW}/stm32f401/X_4.bin
	cp ${B}/out-eddy-rp2040/klipper.uf2 ${FW}/eddy-rp2040/klipper.uf2
	for m in stm32f401 eddy-rp2040 host-mcu; do
		cp ${B}/out-$m/klipper.dict ${FW}/$m/klipper.dict
		cp ${B}/out-$m/config ${FW}/$m/config
	done
	cd ${FW} && python3 -c 'import json; print(json.load(open("stm32f401/klipper.dict"))["version"])' > VERSION &&
		find . -type f ! -name SHA256SUMS | sort | xargs sha256sum > SHA256SUMS
}
do_install() {
	install -d ${D}/usr/share/neptune
	cp -R --no-preserve=ownership ${FW} ${D}/usr/share/neptune/firmware
	install -D -m 0755 ${B}/out-host-mcu/klipper.elf ${D}${bindir}/klipper_mcu
	install -D -m 0755 ${S}/lib/rp2040_flash/rp2040_flash ${D}/usr/libexec/neptune/rp2040_flash
	install -D -m 0755 ${P_}/neptune-flash-mcu ${D}${sbindir}/neptune-flash-mcu
}
inherit deploy
do_deploy() {
	rm -rf ${DEPLOYDIR}/mcu-firmware
	cp -R ${FW} ${DEPLOYDIR}/mcu-firmware
}
addtask deploy after do_compile before do_build
FILES:${PN} = "/usr/share/neptune/firmware ${bindir}/klipper_mcu /usr/libexec/neptune ${sbindir}/neptune-flash-mcu"
RDEPENDS:${PN} = "stm32flash libusb1"
# The firmware files are for the MCUs, not the target
INSANE_SKIP:${PN} = "arch"
