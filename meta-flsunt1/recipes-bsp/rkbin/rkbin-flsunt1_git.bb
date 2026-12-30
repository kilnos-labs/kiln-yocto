SUMMARY = "Rockchip's DDR init, SPL and OP-TEE for the RV1126, and their packing tools"
DESCRIPTION = "The files of the pinned rkbin commit that u-boot-kiln-flsunt1 packs \
(board/flsunt1/uboot/build.sh): closed binaries, never kept in a repository of Kiln's."
HOMEPAGE = "https://github.com/rockchip-linux/rkbin"
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://LICENSE;md5=e1d83c54b4e0b5e550769dd04f092f6c"
# Accepted only where a build needs it (kas/flsunt1.yml LICENSE_FLAGS_ACCEPTED)
LICENSE_FLAGS = "rockchip-rkbin"
# DDR init v1.16, SPL v1.11, OP-TEE v2.16 (the .ini files name them)
SRC_URI = "git://github.com/rockchip-linux/rkbin.git;protocol=https;nobranch=1"
SRCREV = "3e288fe814e059dd06833495f845cab04ac20a5c"
PV = "0+git"
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
S = "${UNPACKDIR}/${BP}"
inherit nopackages
INHIBIT_DEFAULT_DEPS = "1"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsunt1"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
# The tools are x86_64 programs of the build machine
INHIBIT_SYSROOT_STRIP = "1"
do_install() {
	r=${D}${datadir}/rkbin-flsunt1
	install -d $r/RKBOOT $r/RKTRUST $r/bin/rv11 $r/tools
	install -m 0644 ${S}/LICENSE $r/
	install -m 0644 ${S}/RKBOOT/RV1126MINIALL.ini $r/RKBOOT/
	install -m 0644 ${S}/RKTRUST/RV1126TOS.ini $r/RKTRUST/
	for f in $(sed -n 's/^\(Path1\|FlashData\|FlashBoot\|TOSTA\)=\(bin\/[^,]*\).*/\2/p' \
			${S}/RKBOOT/RV1126MINIALL.ini ${S}/RKTRUST/RV1126TOS.ini | tr -d '\r' | sort -u); do
		install -m 0644 ${S}/$f $r/$f
	done
	install -m 0755 ${S}/tools/boot_merger $r/tools/
}
SYSROOT_DIRS = "${datadir}"
