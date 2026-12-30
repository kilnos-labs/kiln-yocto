SUMMARY = "The FLSUN T1 Pro's boot loader as Kiln builds it (board/flsunt1/uboot/build.sh)"
DESCRIPTION = "Rockchip's U-Boot (next-dev, rv1126_defconfig) with Kiln's patches: idblock.bin \
(Rockchip's DDR init and SPL), uboot.img (U-Boot and Rockchip's OP-TEE) and the loader for \
Rockchip's USB tools, packed by U-Boot's own make.sh with the files of rkbin-flsunt1."
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://Licenses/README;md5=a2c678cfd4a4d97135585cad908541c6"
ARMTC = "gcc-arm-10.3-2021.07-x86_64-arm-none-linux-gnueabihf"
# Kiln's patches (file://flsunt1/uboot/) are committed on top by do_kiln_patch,
# as build.sh does it: the version string has the commit's hash
SRC_URI = "git://github.com/rockchip-linux/u-boot.git;protocol=https;nobranch=1;destsuffix=flsun/u-boot \
           https://developer.arm.com/-/media/Files/downloads/gnu-a/10.3-2021.07/binrel/${ARMTC}.tar.xz;name=armtc;subdir=flsun/prebuilts/gcc/linux-x86/arm \
           file://flsunt1/uboot/;subdir=kiln"
SRC_URI[armtc.sha256sum] = "aa074fa8371a4f73fecbd16bd62c8b1945f23289e26414794f130d6ccdf8e39c"
SRCREV = "1c535d65b8509f388d09e49fb6961f49fda35a1d"
PV = "2017.09+git"
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"
inherit kiln-src deploy nopackages
S = "${UNPACKDIR}/flsun/u-boot"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsunt1"
INHIBIT_DEFAULT_DEPS = "1"
# setarch and hexdump: util-linux
DEPENDS = "rkbin-flsunt1 bc-native bison-native flex-native dtc-native openssl-native util-linux-native"
# make.sh packs in its own tree and in ../rkbin: a changed input unpacks a
# fresh one
do_unpack[cleandirs] += "${UNPACKDIR}"
do_unpack[vardeps] += "do_kiln_patch do_compile"

do_configure[noexec] = "1"
do_kiln_patch() {
	cd ${S}
	for p in ${UNPACKDIR}/kiln/flsunt1/uboot/patches/*.patch; do
		git -c user.name="Kiln OS" -c user.email=kiln@localhost \
			-c gc.auto=0 am -q --committer-date-is-author-date $p || bbfatal "$p doesn't apply"
	done
}
addtask kiln_patch after do_patch before do_configure

do_compile() {
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS CC CXX CPP LD AR AS NM OBJCOPY OBJDUMP STRIP RANLIB
	W=${UNPACKDIR}/flsun
	rm -rf $W/rkbin $W/bin && mkdir -p $W/bin
	cp -R ${STAGING_DATADIR}/rkbin-flsunt1 $W/rkbin
	# Its Makefile calls "cc" for the tools of the build machine: OE's, with
	# the native sysroot (OpenSSL). U-Boot of 2017 is C from before GCC 14
	# made these errors
	cat > $W/bin/cc <<EOC
#!/bin/sh
exec ${BUILD_CC} ${BUILD_CPPFLAGS} -std=gnu11 -fcommon "\$@" -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion -Wno-error=incompatible-pointer-types ${BUILD_LDFLAGS}
EOC
	# The FIT packer's gzip: without the files' times in it
	printf '#!/bin/sh\nexec %s -n "$@"\n' "$(command -v gzip)" > $W/bin/gzip
	chmod 0755 $W/bin/cc $W/bin/gzip
	export PATH=$W/bin:$PATH
	cd ${S}
	git config core.abbrev 7
	export USER=kiln
	export SOURCE_DATE_EPOCH=$(git log -1 --format=%ct)
	rm -f idblock.bin uboot.img *_loader_*.bin
	# Rockchip's FIT packer leaves host addresses in the FIT's
	# /memreserve/ (U-Boot ignores them): with address space randomization
	# off they are the same every run. Docker's default seccomp profile may
	# refuse that: built all the same, those bytes then differ
	A="setarch $(uname -m) -R"
	if ! $A true 2>/dev/null; then
		bbwarn "address randomization can't be turned off here: uboot.img differs in its /memreserve/ from build to build"
		A=
	fi
	$A bash ./make.sh CROSS_COMPILE=$W/prebuilts/gcc/linux-x86/arm/${ARMTC}/bin/arm-none-linux-gnueabihf- rv1126
	bash ./make.sh --idblock
	for f in idblock.bin uboot.img; do [ -s $f ] || bbfatal "make.sh made no $f"; done
}
do_install[noexec] = "1"
do_deploy() {
	o=${DEPLOYDIR}/flsunt1-bootloader
	rm -rf $o && install -d $o
	install -m 0644 ${S}/idblock.bin ${S}/uboot.img ${S}/*_loader_*.bin $o/
	(cd $o && sha256sum * > SHA256SUMS)
}
addtask deploy after do_compile before do_build
