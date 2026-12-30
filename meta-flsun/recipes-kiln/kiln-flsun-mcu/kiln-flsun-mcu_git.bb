SUMMARY = "Klipper firmware for FLSUN's main board and the tool that flashes it (package/kiln-flsun-mcu)"
DESCRIPTION = "The STM32F103 main board's and the V400 accelerometer board's Klipper, from \
the same source as the host's, the regular T1's start shim and RAM flasher (checked against \
the sha256 the tool carries), Klipper's spi_flash with its FatFs library, and kiln-flsun-mcu."
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"
# KLIPPER_COMMIT, KLIPPER_DESCRIBE: meta-kiln conf/distro/include/kiln-pins.inc
PV = "0.14.0+git17"
# Buildroot's arm-gnu-toolchain, prebuilt (as neptune4max-mcu-firmware)
SRC_URI = "git://github.com/Klipper3d/klipper.git;protocol=https;nobranch=1;destsuffix=${BP} \
           https://developer.arm.com/-/media/Files/downloads/gnu/13.2.rel1/binrel/arm-gnu-toolchain-13.2.rel1-x86_64-arm-none-eabi.tar.xz;name=armtc;subdir=armtc \
           file://kiln-flsun-mcu/;subdir=kiln"
SRC_URI[armtc.sha256sum] = "6cd1bbc1d9ae57312bcd169ae283153a9572bd6a8e4eeae2fedfbc33b115fdbb"
SRCREV = "${KLIPPER_COMMIT}"
# The host's Klipper: the same patches (buildroot/patches/shared/klipper)
KILN_PATCH_PKG = "klipper"
inherit kiln-src kiln-patches python3native
S = "${UNPACKDIR}/${BP}"
B = "${WORKDIR}/build"
P_ = "${UNPACKDIR}/kiln/kiln-flsun-mcu"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsun"

do_configure[noexec] = "1"
do_compile[cleandirs] = "${B}"
# KLIPPER_MCU NAME CONFIG WANTED...: Klipper for a board, and the options its
# config must still have
kiln_mcu_build() {
	name=$1 cfg=$2; shift 2
	o=${B}/out-$name
	mkdir -p $o
	cp ${P_}/$cfg $o/config
	make -C ${B}/klipper PYTHON=python3 KCONFIG_CONFIG=$o/config OUT=$o/ CROSS_PREFIX=$ARM olddefconfig
	make -C ${B}/klipper ${PARALLEL_MAKE} PYTHON=python3 KCONFIG_CONFIG=$o/config OUT=$o/ CROSS_PREFIX=$ARM
	for w in "$@"; do
		grep -qx "$w" $o/config || bbfatal "$name: the config lost $w"
	done
}
do_compile() {
	ARM=$(ls -d ${UNPACKDIR}/armtc/arm-gnu-toolchain-*)/bin/arm-none-eabi-
	cp -R ${P_}/src ${B}/src
	mkdir ${B}/klipper
	(cd ${S} && tar -c --exclude=.git .) | tar -x -C ${B}/klipper
	echo "${KLIPPER_DESCRIBE}-kiln" > ${B}/klipper/klippy/.version
	# KILN_FLSUN_MCU_BUILD_FIRMWARE: Klipper stamps the build time and host
	# into the version of a tree that isn't a git checkout; with
	# klippy/.version it is a known version
	python3 -c 'import sys; p = sys.argv[1]; s = open(p).read(); o = "        cleanbuild = False\n        version = file_version()"; assert o in s, p; open(p, "w").write(s.replace(o, o.split("\n")[1]))' \
		${B}/klipper/scripts/buildcommands.py
	(
		# Klipper's own flags only (OE's are for the image's CPU)
		unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS CC CXX CPP LD AR AS NM OBJCOPY STRIP RANLIB
		kiln_mcu_build mainboard flsun-mainboard.config CONFIG_MACH_STM32F103=y \
			CONFIG_FLASH_APPLICATION_ADDRESS=0x8007000 CONFIG_STM32_SERIAL_USART3=y \
			CONFIG_SERIAL_BAUD=250000
		kiln_mcu_build adxl flsun-adxl.config CONFIG_MACH_STM32F103=y \
			CONFIG_FLASH_APPLICATION_ADDRESS=0x8007000 CONFIG_STM32_USB_PA11_PA12=y \
			CONFIG_STM32_CLOCK_REF_8M=y CONFIG_WANT_ADXL345=y
	)
	m=${B}/src/mcu
	mkdir -p $m/firmware
	cp ${B}/out-mainboard/klipper.bin ${B}/out-mainboard/klipper.dict $m/firmware/
	cp ${B}/out-mainboard/config $m/firmware/klipper.config
	(cd $m/firmware && sha256sum klipper.bin klipper.dict > SHA256SUMS)
	# KILN_FLSUN_MCU_BUILD_NOBL
	(
		cd $m/t1_nobl
		${ARM}as -o ramflash.o ramflash.S
		${ARM}ld -Ttext=0x20008100 -e ramflash -o ramflash.elf ramflash.o
		${ARM}objcopy -O binary ramflash.elf ramflash.bin
		${ARM}as -o shim.o shim.S
		${ARM}ld -Ttext=0x08000040 --section-start=.vectors=0x08000000 -e reset -o shim.elf shim.o
		${ARM}objcopy -O binary shim.elf shim.bin
		${ARM}nm ramflash.elf | awk '$3=="ops"{print $1}' > ramflash.ops
		rm -f *.o *.elf
	)
	python3 ${P_}/check-nobl.py $m
	# KILN_FLSUN_MCU_BUILD_ADXL
	cp ${B}/out-adxl/klipper.bin ${B}/out-adxl/klipper.dict $m/adxl/
	cp ${B}/out-adxl/config $m/adxl/klipper.config
	(
		cd $m/adxl
		${ARM}as -o ramflash.o ramflash.S
		${ARM}ld -Ttext=0x20005200 -e ramflash -o ramflash.elf ramflash.o
		${ARM}objcopy -O binary ramflash.elf ramflash.bin
		[ "$(${ARM}nm ramflash.elf | awk '$3=="ops"{print $1}')" = 200052d0 ] || bbfatal "adxl: ramflash's ops moved"
		${ARM}as -o shim.o shim.S
		${ARM}ld -Ttext=0x08001538 -e reset -o shim.elf shim.o
		${ARM}objcopy -O binary shim.elf shim.bin
		[ $(stat -c %s shim.bin) = 16 ] || bbfatal "adxl: shim.bin isn't 16 bytes"
		rm -f ramflash.o ramflash.elf shim.o shim.elf
		sha256sum klipper.bin klipper.dict ramflash.bin shim.bin > SHA256SUMS
	)
	# Klipper's spi_flash loads fatfs.so, which it would build with gcc on
	# first use: built here
	${CC} ${CFLAGS} -Wall -O2 -shared -fPIC -flto -fwhole-program -fno-use-linker-plugin \
		${LDFLAGS} -o ${B}/fatfs.so ${S}/lib/fatfs/ff.c ${S}/lib/fatfs/ffsystem.c \
		${S}/lib/fatfs/ffunicode.c ${S}/scripts/spi_flash/fatfs_api.c
}
# KILN_FLSUN_MCU_INSTALL_TARGET_CMDS
do_install() {
	K=${D}/usr/lib/klipper
	install -d $K/scripts $K/lib $K/klippy/extras
	cp -R --no-preserve=ownership ${S}/scripts/spi_flash ${S}/scripts/update_mks_robin.py $K/scripts/
	cp -R --no-preserve=ownership ${S}/lib/fatfs $K/lib/
	install -m 0755 ${B}/fatfs.so $K/scripts/spi_flash/fatfs.so
	L=${D}/usr/lib/kiln-flsun-mcu
	install -d $L ${D}${bindir}
	cp -R --no-preserve=ownership ${B}/src/kiln_t1_mcu.py ${B}/src/kiln_flsun_adxl.py \
		${B}/src/mcu ${B}/src/tools $L/
	chmod 0755 $L/kiln_t1_mcu.py $L/kiln_flsun_adxl.py $L/tools/*.py
	ln -s ../lib/kiln-flsun-mcu/kiln_flsun_adxl.py ${D}${bindir}/kiln-flsun-adxl
	ln -s kiln-flsun-mcu ${D}/usr/lib/kiln-t1-mcu
	ln -s ../lib/kiln-flsun-mcu/kiln_t1_mcu.py ${D}${bindir}/kiln-flsun-mcu
	ln -s kiln-flsun-mcu ${D}${bindir}/kiln-t1-mcu
	install -D -m 0755 ${B}/src/S60kiln-flsun-mcu ${D}${sysconfdir}/init.d/S60kiln-flsun-mcu
	install -D -m 0644 ${B}/src/t1-mcu.conf ${D}/usr/share/kiln/t1-mcu.conf
	install -m 0644 ${B}/src/klippy/kiln_flsun_mcu.py ${B}/src/klippy/kiln_t1_mcu.py $K/klippy/extras/
	find ${D} -name __pycache__ -prune -exec rm -rf {} +
}
FILES:${PN} = "/usr/lib/klipper /usr/lib/kiln-flsun-mcu /usr/lib/kiln-t1-mcu ${bindir} \
	${sysconfdir}/init.d /usr/share/kiln"
# fatfs.so is loaded by path (cffi), not a -dev link
RDEPENDS:${PN} = "klipper python3-core python3-cffi python3-pyserial"
