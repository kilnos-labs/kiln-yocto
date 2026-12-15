SUMMARY = "chainload.ko: starts Kiln's kernel from the printer's stock Linux 5.10.186 (Kiln OS kernel-ingenic66/chainload)"
DESCRIPTION = "Built against a linux-5.10.186 tree prepared by Kiln's own \
chainload/setup.sh (the stock kernel's module ABI), as Buildroot's \
ad5x-kernel66 does. Installs /usr/lib/ad5x/kernel66/chainload.ko; the bench \
variant chainload_uboot.ko goes to the deploy folder (bench/) only."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://kernel-ingenic66/chainload/chainload.c;beginline=1;endline=1;md5=50d2ba0afecd20f74c12a4bdbcfcfe61"

inherit kernel-arch deploy

COMPATIBLE_MACHINE = "^(ad5x|creator5)$"
PACKAGE_ARCH = "${MACHINE_ARCH}"
INHIBIT_DEFAULT_DEPS = "1"
DEPENDS = "virtual/cross-binutils virtual/cross-cc bc-native bison-native flex-native"
# Host tools of 5.10's modules_prepare: scripts/extract-cert (the stock
# options turn SYSTEM_TRUSTED_KEYRING on) links libcrypto; 5.10 finds it
# with plain "pkg-config" (CRYPTO_CFLAGS/CRYPTO_LIBS in scripts/Makefile)
DEPENDS += "openssl-native pkgconfig-native"

# Kiln buildroot/PINS LINUX_510_URL / LINUX_510_SHA256 (checked at parse
# time below). Not unpacked: setup.sh checks the tarball's sha256 itself
# and unpacks it.
LINUX_510_VERSION = "5.10.186"
SRC_URI = "${KILN_510_URL};unpack=0;subdir=k510"
SRC_URI[sha256sum] = "1e60296a135d272bb7ce645f6ae68fbd4ffd1972cb4b82c38c6faa1172481be3"

# Kiln's chainload folder. setup.sh reads the tarball's URL and sha256 from
# ../../buildroot/PINS: written from this recipe's values (equal to Kiln's,
# checked below), so Kiln's other pins don't rebuild the module.
FILESEXTRAPATHS:prepend := "${KILN_SRC}:"
SRC_URI += "file://kernel-ingenic66/chainload;subdir=kiln"
KILN_510_URL = "https://cdn.kernel.org/pub/linux/kernel/v5.x/linux-${LINUX_510_VERSION}.tar.xz"
S = "${UNPACKDIR}/kiln"
B = "${WORKDIR}/build"

python __anonymous() {
    import os, re
    src = d.getVar('KILN_SRC')
    pins = os.path.join(src or '', 'buildroot/PINS')
    if not src or not os.path.isfile(pins):
        raise bb.parse.SkipRecipe('KILN_SRC has no buildroot/PINS (the Kiln tree)')
    bb.parse.mark_dependency(d, pins)
    with open(pins) as f:
        text = f.read()
    want = {'LINUX_510_SHA256': d.getVarFlag('SRC_URI', 'sha256sum'),
            'LINUX_510_URL': d.getVar('KILN_510_URL')}
    for key, value in sorted(want.items()):
        m = re.search(r'^%s=(\S+)' % key, text, re.M)
        if not m or m.group(1) != value:
            raise bb.parse.SkipRecipe('Kiln buildroot/PINS has %s=%s, this recipe %s' % (key, m.group(1) if m else None, value))
}

KILN_TOOLBIN = "${B}/toolbin"
KILN_KDIR = "${B}/w/linux-${LINUX_510_VERSION}"
KILN_CHAINLOAD = "${S}/kernel-ingenic66/chainload"
# The stock kernel's module ABI (chainload/README.md, "Module ABI check")
KILN_VERMAGIC = "5.10.186+ SMP preempt mod_unload MIPS32_R5 32BIT"

do_configure[cleandirs] = "${B}"
do_configure() {
	# setup.sh and the Makefile call mipsel-linux-* (from TOOLBIN and
	# CROSS_COMPILE): OE's cross tools under those names. gcc gets the
	# prefix maps, so no build path lands in the module; nproc (not a
	# host tool here) answers PARALLEL_MAKE's job count.
	install -d ${KILN_TOOLBIN}
	for t in as ar nm strip objcopy objdump readelf size addr2line; do
		ln -sf $(command -v ${TARGET_PREFIX}$t) ${KILN_TOOLBIN}/mipsel-linux-$t
	done
	ln -sf $(command -v ${TARGET_PREFIX}ld.bfd) ${KILN_TOOLBIN}/mipsel-linux-ld
	# setup.sh puts TOOLBIN first in PATH: 5.10's "pkg-config" calls get
	# the native one (openssl-native's include and lib paths), not the
	# target sysroot's (as OE's pkg-config-native wrapper, which can't be
	# linked here: it calls "pkg-config" from PATH, i.e. itself)
	printf '#!/bin/sh\nexport PKG_CONFIG_PATH="%s"\nexport PKG_CONFIG_LIBDIR="%s"\nunset PKG_CONFIG_SYSROOT_DIR\nexec %s "$@"\n' \
		"${STAGING_LIBDIR_NATIVE}/pkgconfig:${STAGING_DATADIR_NATIVE}/pkgconfig" \
		"${STAGING_LIBDIR_NATIVE}/pkgconfig" "${STAGING_BINDIR_NATIVE}/pkg-config" \
		> ${KILN_TOOLBIN}/pkg-config
	chmod 0755 ${KILN_TOOLBIN}/pkg-config
	printf '#!/bin/sh\nexec %s "$@"\n' \
		"$(command -v ${TARGET_PREFIX}gcc) -fuse-ld=bfd ${DEBUG_PREFIX_MAP} -ffile-prefix-map=${B}=/usr/src/debug/${PN} -ffile-prefix-map=${UNPACKDIR}=/usr/src/debug/${PN}" \
		> ${KILN_TOOLBIN}/mipsel-linux-gcc
	printf '#!/bin/sh\necho %s\n' "${@oe.utils.parallel_make(d) or 1}" > ${KILN_TOOLBIN}/nproc
	chmod 0755 ${KILN_TOOLBIN}/mipsel-linux-gcc ${KILN_TOOLBIN}/nproc
	install -d ${S}/buildroot
	printf 'LINUX_510_URL=%s\nLINUX_510_SHA256=%s\n' "${KILN_510_URL}" "${@d.getVarFlag('SRC_URI', 'sha256sum')}" > ${S}/buildroot/PINS
}

kiln_check_ko() {
	# vermagic and struct module's layout as the stock modules (README.md:
	# .gnu.linkonce.this_module 0x180, init at 0xe0, exit at 0x16c)
	ko=$1
	${TARGET_PREFIX}objcopy -O binary --only-section=.modinfo $ko ${B}/modinfo.bin
	vm=$(tr '\0' '\n' < ${B}/modinfo.bin | sed -n 's/^vermagic=//p' | sed 's/ *$//')
	[ "$vm" = "${KILN_VERMAGIC}" ] || bbfatal "$ko: vermagic '$vm', stock has '${KILN_VERMAGIC}'"
	size=$(${TARGET_PREFIX}readelf -SW $ko | sed 's/^.*\] //' | awk '$1 == ".gnu.linkonce.this_module" { print $5 }')
	[ "$size" = "000180" ] || bbfatal "$ko: .gnu.linkonce.this_module is 0x$size bytes, stock 0x180"
	rel=$(${TARGET_PREFIX}readelf -rW $ko | awk '/^Relocation section/ { s = ($0 ~ /\.rel\.gnu\.linkonce\.this_module/) } s && /R_MIPS/ { print $1 "=" $5 }' | sort | tr '\n' ' ')
	[ "$rel" = "000000e0=init_module 0000016c=cleanup_module " ] ||
		bbfatal "$ko: init/exit at '$rel', stock 000000e0=init_module 0000016c=cleanup_module"
}

do_compile() {
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS MACHINE
	# setup.sh sets HOSTCFLAGS on make's command line but not HOSTLDFLAGS:
	# from the environment, as kernel.bbclass passes them (native lib path
	# and rpath for extract-cert's libcrypto)
	export HOSTLDFLAGS="${BUILD_LDFLAGS}"
	install -d ${B}/w
	cp ${UNPACKDIR}/k510/linux-${LINUX_510_VERSION}.tar.xz ${B}/w/
	# Kiln's setup.sh, unchanged: sha256 check, unpack, malta_defconfig +
	# the stock kernel's options, modules_prepare
	TOOLBIN=${KILN_TOOLBIN} bash ${KILN_CHAINLOAD}/setup.sh ${B}/w
	# ad5x-kernel66.mk BUILD_CMDS: chainload.ko and the bench variant
	oe_runmake -C ${KILN_CHAINLOAD} KDIR=${KILN_KDIR} CROSS_COMPILE=${KILN_TOOLBIN}/mipsel-linux-
	oe_runmake -C ${KILN_CHAINLOAD} uboot KDIR=${KILN_KDIR} CROSS_COMPILE=${KILN_TOOLBIN}/mipsel-linux-
	kiln_check_ko ${KILN_CHAINLOAD}/chainload.ko
	kiln_check_ko ${KILN_CHAINLOAD}/build-uboot/chainload_uboot.ko
}

do_install() {
	install -D -m 0644 ${KILN_CHAINLOAD}/chainload.ko ${D}${nonarch_libdir}/ad5x/kernel66/chainload.ko
}

# ad5x-kernel66.mk INSTALL_IMAGES_CMDS: images/bench, never in the rootfs
do_deploy() {
	install -D -m 0644 ${KILN_CHAINLOAD}/build-uboot/chainload_uboot.ko ${DEPLOYDIR}/bench/chainload_uboot.ko
	(cd ${DEPLOYDIR}/bench && sha256sum chainload_uboot.ko > SHA256SUMS)
}
addtask deploy after do_compile before do_build

FILES:${PN} = "${nonarch_libdir}/ad5x/kernel66/chainload.ko"
# As Buildroot: the module goes into the stock kernel exactly as built
# (Buildroot strips only executables and .so files)
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
