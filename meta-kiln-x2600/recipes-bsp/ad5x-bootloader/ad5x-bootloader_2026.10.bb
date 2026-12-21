SUMMARY = "Kiln's own boot loader for the X2600 printers: SPL and U-Boot proper"
DESCRIPTION = "U-Boot v2026.10 with Kiln's patches (u-boot/patches), built and \
checked by Kiln's u-boot/build.sh as Buildroot's package/ad5x-bootloader does: \
spl-mmc.img (the SPL as the boot ROM loads it, at most 24 KiB) and \
u-boot-emmc.img (U-Boot proper as a uImage for eMMC 0xA400), for the recovery \
OS's opt-in ad5x-bootloader-install (/usr/share/ad5x/bootloader). Nothing \
writes them by itself. Kiln: docs/own-boot-loader.md."
HOMEPAGE = "https://www.denx.de/project/u-boot/"
# U-Boot and Kiln's patches (their new files: SPDX GPL-2.0+)
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://Licenses/README;md5=2ca5f2c35c8cc335f0a19756634782f1 \
	file://Licenses/gpl-2.0.txt;md5=b234ee4d69f5fce4486a80fdaf4a4263"

# The release tarball. Kiln pins GitHub's archive of tag v2026.10 (sha256
# f943a883..., u-boot/build.sh USHA256), which OE's src-uri-bad QA refuses
# (unstable GitHub archives). Buildroot's source mirror has the release as a
# .tar.bz2: checked 2026-12-15, the unpacked tree is the same as the GitHub
# archive's, file for file and mode for mode (41465 entries; diff -r and
# find -printf '%y %m %P %l' compared). Its top folder is u-boot-v2026.10.
SRC_URI = "https://sources.buildroot.net/uboot/u-boot-${PV}.tar.bz2 \
	file://u-boot/;subdir=kiln \
	${@ad5x_uboot_patches(d)}"
SRC_URI[sha256sum] = "3f856da3cbbc93af51ff95fde18588a348b4a26723b01d9841e999d988481015"
S = "${UNPACKDIR}/u-boot-v${PV}"
# Built in the source tree with O= below it, as Buildroot does (O=$(@D)/
# kiln-out): Kbuild's srctree is then "..", so no build path reaches the
# binaries (-fmacro-prefix-map) or the stack report
B = "${S}"
K = "${UNPACKDIR}/kiln/u-boot"

# Kiln's files: KILN_SRC (the kas checkout of the Kiln tree)
FILESEXTRAPATHS:prepend := "${KILN_SRC}:"

# Kiln's patches, every u-boot/patches/*.patch in name order (Buildroot's
# AD5X_BOOTLOADER_APPLY_KILN_PATCHES and build.sh: the shell glob, patch -p1).
# All 61 at Kiln 78cf80d5 apply to the tarball with -F0 (no fuzz, no offset).
def ad5x_uboot_patches(d):
    import glob, os
    src = d.getVar('KILN_SRC') or ''
    pats = sorted(glob.glob(os.path.join(src, 'u-boot', 'patches', '*.patch')))
    return ' '.join('file://u-boot/patches/' + os.path.basename(p) for p in pats)
# 0061 renames files (git rename headers): applied with plain GNU patch, as
# Buildroot does, not quilt
PATCHTOOL = "patch"
# Kiln's patch files carry no Upstream-Status header: a warning, not a
# failed build (as meta-kiln's kiln-patches class)
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"

# The SPL's banner and the uImage header carry the build time: the boot
# loader content's date from Kiln's u-boot/epoch.sh (the last commit to the
# patches, build.sh, the tools it runs and the Containerfile, never before
# v1.3.0-rc6's 1797426040), as Buildroot's ad5x-bootloader.mk and a laptop
# build.sh take it. Kiln's tools/test_bootloader_epoch.py checks this
# function against the .mk. Empty if the script can't run: build.sh then
# runs it itself (its copy has no git: the floor).
def ad5x_uboot_epoch(d):
    import os, subprocess
    try:
        out = subprocess.run(['sh', os.path.join(d.getVar('KILN_SRC'), 'u-boot', 'epoch.sh')],
                             check=True, capture_output=True, text=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError, TypeError):
        out = ''
    return out if out.isdigit() else ''
KILN_UBOOT_EPOCH := "${@ad5x_uboot_epoch(d)}"

# The bare cross compiler, without OE's TUNE_CCARGS (as u-boot.inc: only
# TOOLCHAIN_OPTIONS). Buildroot's wrapper adds no -march/-mfp64/-mnan
# either (BR2_DEBUG_WRAPPER=1 on Kiln's Buildroot gcc, 2026-12-15: only
# --sysroot, -fstack-protector-strong, -fPIE -pie, -Wl,-z,now/relro, which
# U-Boot overrides with -fno-stack-protector, -fno-PIE, -fno-pic and links
# with ld). The MIPS32r5/NaN2008/FP64 defaults are built into both gcc's
# (--with-arch=mips32r5 --with-nan=2008 --with-fp-32=64) and U-Boot's
# -march=mips32r2 -msoft-float replace them. An explicit -march=mips32r5 in
# front makes the driver add -mips32r5, which cc1 refuses next to U-Boot's
# -march=mips32r2 ("'-mips32r5' conflicts ..."): round 1's failure.
#
# GCC 15 (OE) against Buildroot's 14.3, the SPL and U-Boot tested on the
# printers: a {0} initializer no longer clears the whole union, only its
# first member (gcc.gnu.org/gcc-15/changes.html, 2026-12-15); U-Boot
# 2026.10 doesn't set the option back. -fzero-init-padding-bits=unions is
# GCC's documented way to keep the old behaviour (=all would also clear
# struct padding, which gcc 14 didn't promise). In the compiler link, not
# KCFLAGS: build.sh's stack check build sets KCFLAGS on make's command
# line, and its SPL must equal the real one. The other default changes
# there don't reach this code: gnu23 by default (U-Boot passes -std=gnu11,
# target and host), the -O2 vectorizer cost model (U-Boot builds -Os, soft
# float, no MSA); none for MIPS.
KILN_UBOOT_CROSS_FLAGS = "${TOOLCHAIN_OPTIONS} -fzero-init-padding-bits=unions"

# No C library needed (freestanding, U-Boot's private libgcc): only the
# cross compiler, as the kernel class. Host tools: bison/flex (dtc), bc
# (the SPL footprint check, scripts/Makefile.xpl), OpenSSL (mkimage,
# CONFIG_TOOLS_LIBCRYPTO); python3 for Kiln's tools/*.py (standard library only)
INHIBIT_DEFAULT_DEPS = "1"
DEPENDS = "virtual/cross-binutils virtual/cross-cc bison-native flex-native bc-native openssl-native"
inherit python3native deploy

PROVIDES += "virtual/bootloader"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "x2600"

python () {
    if not d.getVar('KILN_UBOOT_BOARD'):
        raise bb.parse.SkipRecipe('no KILN_UBOOT_BOARD: the machine conf does not include ad5x-bootloader.inc')
    src = d.getVar('KILN_SRC')
    if not src or not os.path.isfile(os.path.join(src, 'u-boot', 'build.sh')):
        raise bb.parse.SkipRecipe('no Kiln tree: KILN_SRC/u-boot/build.sh missing')
    if not ad5x_uboot_patches(d):
        raise bb.parse.SkipRecipe('no patches in KILN_SRC/u-boot/patches')
}

do_configure[noexec] = "1"

# Kiln's u-boot/build.sh, unchanged, on the patched tree (USRC): the main
# build, the chainload-test SPL, the stack check build and every check (the
# boot ROM's 24 KiB, the SPL's memory map and stack, U-Boot's size). It takes
# Debian's cross compiler name (mipsel-linux-gnu-) from PATH: a folder of
# links to OE's cross tools under that name keeps OE's PATH (native
# bison/flex/bc/python3); TOOLBIN must not hold a mipsel-linux-gcc, or
# build.sh resets PATH to the host's. U-Boot's host compiler is "cc" (not
# in HOSTTOOLS): OE's BUILD_CC with the native sysroot's flags, as
# u-boot.inc's HOSTCC.
do_compile() {
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS MAKEFLAGS MFLAGS MAKELEVEL FIRST_MIB_DUMP FIRST_MIB_ALSO
	t=${WORKDIR}/kiln-cross
	rm -rf $t && mkdir -p $t
	for f in ${STAGING_BINDIR_TOOLCHAIN}/${TARGET_PREFIX}*; do
		ln -s $f $t/mipsel-linux-gnu-${f##*/${TARGET_PREFIX}}
	done
	[ -e $t/mipsel-linux-gnu-gcc ] || bbfatal "no ${TARGET_PREFIX}gcc in ${STAGING_BINDIR_TOOLCHAIN}"
	rm $t/mipsel-linux-gnu-gcc
	cat > $t/mipsel-linux-gnu-gcc <<EOF
#!/bin/sh
exec ${STAGING_BINDIR_TOOLCHAIN}/${TARGET_PREFIX}gcc ${KILN_UBOOT_CROSS_FLAGS} "\$@"
EOF
	cat > $t/cc <<EOF
#!/bin/sh
exec ${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS} "\$@"
EOF
	chmod 0755 $t/mipsel-linux-gnu-gcc $t/cc

	cd ${S}
	PATH=$t:$PATH TOOLBIN=/nonexistent USRC=${S} WORK=${S}/kiln-work O=${S}/kiln-out \
		JOBS=${@oe.utils.parallel_make(d) or 1} BOARD=${KILN_UBOOT_BOARD} \
		SOURCE_DATE_EPOCH=${KILN_UBOOT_EPOCH} \
		bash ${K}/build.sh

	dist=${S}/kiln-out/dist
	# what ad5x-bootloader.mk installs: SHA256SUMS of the two images only
	(cd $dist && sha256sum spl-mmc.img u-boot-emmc.img > ${S}/kiln-out/SHA256SUMS)
	spl=$(stat -c %s $dist/spl-mmc.img)
	ub=$(stat -c %s $dist/u-boot-emmc.img)
	[ $spl -le ${KILN_SPL_MAX_BYTES} ] && [ $(expr $spl % 512) -eq 0 ] ||
		bbfatal "spl-mmc.img is $spl bytes: more than ${KILN_SPL_MAX_BYTES} or not whole 512-byte blocks"
	bbnote "spl-mmc.img $spl of ${KILN_SPL_MAX_BYTES} bytes; u-boot-emmc.img $ub bytes; $(head -2 $dist/report.txt | tail -1)"
}

# The recovery OS's files (ad5x-bootloader.mk INSTALL_TARGET_CMDS). report.txt
# names spl-usb*.bin by the build's absolute path (ad5x_spl_image.py
# usb-image): cut to the file name, or the TMPDIR path would be in the image
# (buildpaths QA). Buildroot's has its own build path there.
do_install() {
	D0=${S}/kiln-out/dist
	install -d ${D}${datadir}/ad5x/bootloader
	install -m 0644 $D0/spl-mmc.img $D0/u-boot-emmc.img ${S}/kiln-out/SHA256SUMS \
		${D}${datadir}/ad5x/bootloader/
	sed "s|$D0/||g" $D0/report.txt > ${D}${datadir}/ad5x/bootloader/report.txt
	chmod 0644 ${D}${datadir}/ad5x/bootloader/report.txt
}
FILES:${PN} = "${datadir}/ad5x/bootloader"

# The whole dist (Buildroot: images/bootloader): u-boot.bin, spl-usb2.bin
# for tools/make_rescue_kit.sh and release.sh, the map, the reports, and
# build.sh's SHA256SUMS of all of them, unchanged
do_deploy() {
	install -d ${DEPLOYDIR}/bootloader
	cp ${S}/kiln-out/dist/* ${DEPLOYDIR}/bootloader/
}
addtask deploy after do_compile before do_build
