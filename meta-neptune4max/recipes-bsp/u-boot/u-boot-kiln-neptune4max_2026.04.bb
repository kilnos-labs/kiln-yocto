SUMMARY = "The Neptune 4 Max's boot loader as Kiln builds it (board/neptune4max/uboot/build.sh)"
DESCRIPTION = "U-Boot 2026.04 + Armbian's MKS-PI patches + Kiln's patches and \
neptune.config/neptune.env: the eMMC build (0x00200000), the chainload build \
(0x00800000) and the QEMU test build; then idbloader.img, uboot.img and trust.img \
with the pinned rkbin files, checked against the printers' sha256 (PINS)."
# U-Boot: GPL-2.0-or-later. The rkbin files (DDR init, miniloader, BL31 and
# the two packing tools) are Rockchip binaries: "Proprietary", the licence
# text of the rkbin repository. The pinned rkbin commits (2017-2019) have no
# licence file; rkbin added LICENSE in 2023 (b4558da) for the repository's
# binaries, taken here at its latest revision cfa41e40 (2026-06-10); OE has a
# generic "Proprietary", and do_populate_lic copies this text beside it
LICENSE = "GPL-2.0-or-later & Proprietary"
LIC_FILES_CHKSUM = "file://Licenses/README;md5=2ca5f2c35c8cc335f0a19756634782f1 \
	file://../rkbin/rkbin-cfa41e40-LICENSE;md5=e1d83c54b4e0b5e550769dd04f092f6c"
# Accepted only where a build needs it (kas/neptune4max.yml LICENSE_FLAGS_ACCEPTED)
LICENSE_FLAGS = "rockchip-rkbin"
# board/neptune4max/PINS
SRC_URI = "https://sources.buildroot.net/uboot/u-boot-${PV}.tar.bz2;name=uboot \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/533f07f3878bbc080da69d4db55afbf9dfe0b0c4/bin/rk33/rk3328_ddr_333MHz_v1.16.bin;name=ddr;subdir=rkbin;unpack=0 \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/533f07f3878bbc080da69d4db55afbf9dfe0b0c4/bin/rk33/rk322xh_miniloader_v2.50.bin;name=miniloader;subdir=rkbin;unpack=0 \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/9ec911a392138dd49402bf78fe068be477943a04/bin/rk33/rk322xh_bl31_v1.44.elf;name=bl31;subdir=rkbin;unpack=0 \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/533f07f3878bbc080da69d4db55afbf9dfe0b0c4/tools/loaderimage;name=loaderimage;subdir=rkbin;unpack=0;downloadfilename=rkbin-533f07f3-loaderimage \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/533f07f3878bbc080da69d4db55afbf9dfe0b0c4/tools/trust_merger;name=trustmerger;subdir=rkbin;unpack=0;downloadfilename=rkbin-533f07f3-trust_merger \
	https://raw.githubusercontent.com/rockchip-linux/rkbin/cfa41e402e7f5dcd41d06f0394de50d4357ad16a/LICENSE;name=rkbinlicense;subdir=rkbin;unpack=0;downloadfilename=rkbin-cfa41e40-LICENSE \
	file://neptune4max/uboot/;subdir=kiln \
	file://neptune4max/PINS;subdir=kiln"
SRC_URI[uboot.sha256sum] = "ac7c04b8b7004923b00a4e5d6699c5df4d21233bac9fda690d8cfbc209fff2fd"
SRC_URI[ddr.sha256sum] = "98719e046cc8f33ca31ce93a569dc3d4ee16498df76f9e1f3d18c2f4d717ac70"
SRC_URI[miniloader.sha256sum] = "b0c22fd22726905b64004b350d2e664e3f15aef2c27c1a88f0a6125228e4139d"
SRC_URI[bl31.sha256sum] = "4d8869f4d6ee9baeb65120b459fa5fca81a2a15d9b12357a85fb3c3180aec622"
SRC_URI[loaderimage.sha256sum] = "bcb8cb9e1b4d21289b9c00897940926410f2dbaa6a73d696051e801db1679a53"
SRC_URI[rkbinlicense.sha256sum] = "1b3cfbd212ef0e645b34aa6beee07343ce954a4f512338f12317ab297a9c9829"
SRC_URI[trustmerger.sha256sum] = "30fdf4aa715b1bedb8d0e0a84c6024366c4f655b934ef514166be7380ad483f1"
FILESEXTRAPATHS:prepend := "${KILN_SRC}/buildroot/board:"
S = "${UNPACKDIR}/u-boot-${PV}"
K = "${UNPACKDIR}/kiln/neptune4max/uboot"
RK = "${UNPACKDIR}/rkbin"
DEPENDS = "flex-native bison-native bc-native dtc-native python3-setuptools-native swig-native \
	openssl-native gnutls-native util-linux-native"
inherit python3native deploy
PACKAGE_ARCH = "${MACHINE_ARCH}"
EXTRA_OEMAKE = 'CROSS_COMPILE=${TARGET_PREFIX} CC="${TARGET_PREFIX}gcc ${TOOLCHAIN_OPTIONS} ${DEBUG_PREFIX_MAP}" \
	HOSTCC="${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS}" \
	STAGING_INCDIR=${STAGING_INCDIR_NATIVE} STAGING_LIBDIR=${STAGING_LIBDIR_NATIVE}'
B = "${WORKDIR}/build"
do_configure[noexec] = "1"

# uboot/build.sh: the patches (Armbian's, then Kiln's), applied as the script does
do_kiln_patch() {
	cd ${S}
	[ ! -e .kiln-patched ] || return 0
	for p in ${K}/patches/armbian/*.patch ${K}/patches/0*.patch; do
		echo "uboot: apply $(basename $p)"
		patch -p1 -N -s --no-backup-if-mismatch < $p
	done
	cp ${K}/neptune.env board/rockchip/evb_rk3328/neptune.env
	touch .kiln-patched
}
addtask kiln_patch after do_patch before do_compile

kiln_uboot_build() {
	o=${B}/build-$1
	mkdir -p $o
	{ cat configs/mkspi-rk3328_defconfig ${K}/neptune.config; echo "CONFIG_TEXT_BASE=$2"; } > configs/neptune-$1_defconfig
	oe_runmake O=$o neptune-$1_defconfig
	oe_runmake O=$o u-boot-dtb.bin
	grep -qx "CONFIG_TEXT_BASE=$2" $o/.config || bbfatal "uboot: TEXT_BASE is not $2"
	for opt in ROCKCHIP_ETH1ADDR_PLUS_0X20 BOOTP_TFTP_SERVER_OPTION FAT_WRITE FS_SQUASHFS ENV_IS_NOWHERE; do
		grep -qx "CONFIG_$opt=y" $o/.config || bbfatal "uboot: CONFIG_$opt missing"
	done
}
do_compile() {
	unset LDFLAGS CFLAGS CPPFLAGS
	cd ${S}
	kiln_uboot_build emmc 0x00200000
	kiln_uboot_build chainload 0x00800000
	q=${B}/build-qemu
	mkdir -p $q
	cat configs/qemu_arm64_defconfig - > configs/neptune-qemu_defconfig <<'QEMU'
CONFIG_BOOTDELAY=1
# CONFIG_ENV_IS_IN_FLASH is not set
CONFIG_ENV_IS_NOWHERE=y
CONFIG_CMD_SETEXPR=y
CONFIG_FAT_WRITE=y
CONFIG_FS_SQUASHFS=y
CONFIG_CMD_SQUASHFS=y
CONFIG_ZSTD=y
CONFIG_CMD_PART=y
CONFIG_PARTITION_UUIDS=y
QEMU
	oe_runmake O=$q neptune-qemu_defconfig
	oe_runmake O=$q u-boot.bin

	OUT=${B}/bootloader
	E=${B}/build-emmc
	rm -rf $OUT && mkdir -p $OUT/test
	cp $q/u-boot.bin $OUT/test/u-boot-qemu.bin
	cp $E/u-boot-dtb.bin $OUT/u-boot-dtb.bin
	cp ${B}/build-chainload/u-boot-dtb.bin $OUT/u-boot-chainload.bin
	cp ${RK}/rkbin-533f07f3-loaderimage ${B}/loaderimage
	cp ${RK}/rkbin-533f07f3-trust_merger ${B}/trust_merger
	chmod +x ${B}/loaderimage ${B}/trust_merger
	cd $OUT
	$E/tools/mkimage -n rk3328 -T rksd -d ${RK}/rk3328_ddr_333MHz_v1.16.bin idbloader.img >/dev/null
	cat ${RK}/rk322xh_miniloader_v2.50.bin >> idbloader.img
	${B}/loaderimage --pack --uboot u-boot-dtb.bin uboot.img 0x200000 >/dev/null
	t=${B}/trust
	rm -rf $t && mkdir -p $t
	cat > $t/trust.ini <<INI
[VERSION]
MAJOR=1
MINOR=0
[BL30_OPTION]
SEC=0
[BL31_OPTION]
SEC=1
PATH=${RK}/rk322xh_bl31_v1.44.elf
ADDR=0x10000
[BL32_OPTION]
SEC=0
[BL33_OPTION]
SEC=0
[OUTPUT]
PATH=$OUT/trust.img
INI
	(cd $t && ${B}/trust_merger trust.ini >/dev/null)
	PINS=${UNPACKDIR}/kiln/neptune4max/PINS
	for f in idbloader.img:IDBLOADER_SHA256 trust.img:TRUST_SHA256; do
		have=$(sha256sum ${f%%:*} | cut -d' ' -f1)
		want=$(sed -n "s/^${f#*:}=//p" $PINS)
		[ "$have" = "$want" ] || bbfatal "uboot: ${f%%:*} sha256 $have, expected $want (the printers' current one)"
	done
	sha256sum idbloader.img uboot.img trust.img u-boot-dtb.bin u-boot-chainload.bin > SHA256SUMS
}
do_install[noexec] = "1"
do_deploy() {
	rm -rf ${DEPLOYDIR}/bootloader
	cp -R ${B}/bootloader ${DEPLOYDIR}/bootloader
}
addtask deploy after do_compile before do_build
