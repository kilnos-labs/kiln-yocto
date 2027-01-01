SUMMARY = "The Creator 5's Klipper MCU firmware (tools/build_mcu.sh --printer creator5)"
DESCRIPTION = "Mainline Klipper v0.13.0-800 (9cb99754c) with Kiln's klipper/mcu-patches \
(shared, then creator5) for the heater board and the toolhead (N32G455), the level board \
(N32G430) and the main board (GD32H757, stage A: motor outputs held off), built by Kiln's \
own script with the Arm GNU Toolchain 10.3-2021.10 (docs/creator5/board-firmware.md). \
Deploy folder only (mcu-firmware/), to compare with: an image carries the files kept in \
klipper/mcu-firmware/creator5 that klipper/mcu-dicts/FLASHED_CREATOR5 names \
(board/creator5/post-build.sh), not this build, and nothing here flashes a board."
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://${BP}/COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"

# tools/build_mcu.sh KLIPPER_REV for mainline ("v0.13.0-800, first release
# line with N32G45x at 144 MHz"), not the host's Klipper (kiln-pins.inc)
KLIPPER_MCU_COMMIT = "9cb99754c035b90206ef0a02660f674fc9517e9b"
PV = "0.13.0+git800"
SRCREV = "${KLIPPER_MCU_COMMIT}"
# The compiler docs/creator5/board-firmware.md builds and checks every board
# with (Arm's x86_64 Linux release; sha256 of the download, 2026-12-17)
ARMTC = "gcc-arm-none-eabi-10.3-2021.10"
SRC_URI = "git://github.com/Klipper3d/klipper.git;protocol=https;nobranch=1;destsuffix=${BP} \
           https://developer.arm.com/-/media/Files/downloads/gnu-rm/10.3-2021.10/${ARMTC}-x86_64-linux.tar.bz2;name=armtc;subdir=armtc \
           file://tools/build_mcu.sh;subdir=kiln \
           file://tools/arm_toolchain.sh;subdir=kiln \
           file://tools/check_c5_mainboard_image.py;subdir=kiln \
           file://klipper/mcu-patches/;subdir=kiln \
           file://klipper/mcu-configs/;subdir=kiln"
SRC_URI[armtc.sha256sum] = "97dbb4f019ad1650b732faffcc881689cedc14e2b7ee863d390e0a41ef16c9a3"
inherit kiln-src deploy python3native
S = "${UNPACKDIR}"
B = "${WORKDIR}/build"
# The toolchain runs on the build machine (an x86_64 release)
COMPATIBLE_HOST = "mips.*-linux"
INHIBIT_DEFAULT_DEPS = "1"
# Built for the printer's boards, not for the image's CPU
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "creator5"

do_configure[noexec] = "1"
do_compile[cleandirs] = "${B}"
do_compile() {
	# Kiln's script, unchanged, in a copy of the Kiln tree's parts it reads
	# (REPO = its parent folder): it applies klipper/mcu-patches as commits
	# with fixed committer data into the Klipper checkout (git am), builds
	# each board, refuses an image the boards' boot stages wouldn't take
	# and writes firmware/builds/creator5/<version>/ in REPO. Klipper's own
	# flags only (OE's are for the image's CPU)
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS CC CXX CPP LD AR AS NM OBJCOPY STRIP RANLIB
	cp -R ${UNPACKDIR}/kiln ${B}/repo
	rm -rf ${B}/klipper && cp -R ${UNPACKDIR}/${BP} ${B}/klipper
	mkdir -p ${B}/tmp
	TMPDIR=${B}/tmp KILN_ARM_TOOLCHAIN=${UNPACKDIR}/armtc/${ARMTC} \
		KILN_JOBS=${@oe.utils.parallel_make(d) or 1} \
		bash ${B}/repo/tools/build_mcu.sh --printer creator5 mainline ${B}/klipper
	n=$(ls -d ${B}/repo/firmware/builds/creator5/v* | wc -l)
	[ "$n" = 1 ] || bbfatal "build_mcu.sh: $n builds in firmware/builds/creator5"
	FW=$(ls -d ${B}/repo/firmware/builds/creator5/v*)
	(cd $FW && sha256sum -c --quiet SHA256SUMS)
	rm -rf ${B}/out && cp -R $FW ${B}/out
	basename $FW > ${B}/out/VERSION
}

do_install[noexec] = "1"
do_deploy() {
	rm -rf ${DEPLOYDIR}/mcu-firmware
	cp -R ${B}/out ${DEPLOYDIR}/mcu-firmware
}
addtask deploy after do_compile before do_build
# No package: nothing of it goes into an image (nopackages drops the
# packaging tasks; PACKAGES = "" left do_package to buildhistory, which
# fails on an empty packages-split)
inherit nopackages
