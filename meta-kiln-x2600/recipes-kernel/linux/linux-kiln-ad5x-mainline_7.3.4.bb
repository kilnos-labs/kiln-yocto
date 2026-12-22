SUMMARY = "Mainline Linux 7.3.4 with Kiln's AD5X / X2600 series (Kiln OS kernel-mainline), opt-in beside 6.6"
DESCRIPTION = "The same steps as Kiln's kernel-mainline/build.sh \
(buildroot/package/ad5x-kernel-mainline): patches/shared then patches/ad5x, \
ad5x_defconfig + kiln.config, vmlinuz.bin wrapped by mkuimage.py. Installs \
/usr/lib/ad5x/kernel-mainline/{xImage,release} (package \
ad5x-kernel-mainline); S00ad5x-kernel starts it with chainload.ko from \
ad5x-kernel66 after 'ad5x-kernel mainline on'."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

# A second kernel beside virtual/kernel (linux-kiln-x2600): its own package
# names and its own source/build folders (kernel.bbclass, KERNEL_PACKAGE_NAME)
KERNEL_PACKAGE_NAME = "kernel-mainline"
inherit kernel
# kernel.bbclass always adds virtual/kernel; two recipes that provide it in
# one build are an error in bitbake (runqueue "Multiple .bb files are due
# to be built"), and 6.6 is the machine's virtual/kernel
PROVIDES:remove = "virtual/kernel"

# A machine without KILN_MAINLINE_BOARD (no mainline device tree) skips it
COMPATIBLE_MACHINE = "x2600"

# build.sh KVER/KSHA256 (checked at parse time below); the Neptune's
# kernel uses the same tarball
SRC_URI = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${PV}.tar.xz"
SRC_URI[sha256sum] = "b11b6df8295e8e991ff040b71aaa4994a8b55caa23b6b092907f195b5840fd1f"
S = "${UNPACKDIR}/linux-${PV}"
LINUX_VERSION = "${PV}"
# For a kernel under another package name kernel.bbclass sets both to
# expanded paths under TMPDIR (oe-core's own values are hashed unexpanded,
# without TMPDIR): with them in the signature this kernel was rebuilt in
# every other TMPDIR
STAGING_KERNEL_DIR[vardepvalue] = "kernel-source"
STAGING_KERNEL_BUILDDIR[vardepvalue] = "kernel-build-artifacts"

# The rtw8821c firmware: the same pin as the 6.6 kernel and build.sh
KILN_RTW8821C_FW_COMMIT = "07338f9d33089aba6853cb7b3a1d9a8676c83580"
SRC_URI += "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/rtw88/rtw8821c_fw.bin?id=${KILN_RTW8821C_FW_COMMIT};downloadfilename=rtw8821c_fw-${KILN_RTW8821C_FW_COMMIT}.bin;name=rtw8821c;unpack=0;subdir=kiln-fw"
SRC_URI[rtw8821c.sha256sum] = "2ef409bc418549fcf294061dd0cae1fc22fd9da79b60524950b25de18732f3f0"
DEPENDS += "wireless-regdb flex-native bison-native openssl-native"
# gzip from the recipe's own native sysroot at every compile: do_deploy
# brings gzip-native (pigz, kernel.bbclass) into the same sysroot, so a
# do_compile that ran after an earlier do_deploy used pigz and a fresh one
# the host's GNU gzip: other compressed bytes (IKCONFIG's kernel_config_data and the vmlinuz payload, both through KGZIP)
DEPENDS += "gzip-native"

# Kiln's files (KILN_SRC/kernel-mainline), checksummed file by file
FILESEXTRAPATHS:prepend := "${KILN_SRC}/kernel-mainline:"
# KILN_MAINLINE_BOARD: from the machine conf
KILN_K = "${UNPACKDIR}/kiln"
KILN_MAINLINE_RELEASE = "${PV}-${KILN_MAINLINE_BOARD}"
KILN_MAINLINE_XIMAGE = "xImage-${KILN_MAINLINE_BOARD}-mainline"
KILN_KERNEL_LOADADDR ??= "0x80f00000"
KILN_KERNEL_MAX_BYTES ??= "8388608"
# chainload.c SAFE_MIN (build.sh): the zboot's bss, heap and stack must end
# below it
KILN_CHAINLOAD_SAFE_MIN = "0x02000000"

def kiln_mainline_uris(d):
    """build.sh's inputs: patches/shared/*.patch, then patches/<board>
    (git am order), kiln.config and tools/mkuimage.py."""
    import glob, os
    if not d.getVar('KILN_MAINLINE_BOARD'):
        return ''		# skipped below; SRC_URI is expanded before that
    top = os.path.join(d.getVar('KILN_SRC') or '', 'kernel-mainline')
    rel = []
    for sub in ('shared', d.getVar('KILN_MAINLINE_BOARD')):
        rel += sorted('patches/%s/%s' % (sub, os.path.basename(p))
                      for p in glob.glob(os.path.join(top, 'patches', sub, '*.patch')))
    rel += ['kiln.config', 'tools/mkuimage.py']
    return ' '.join('file://%s;subdir=kiln' % r for r in rel)
SRC_URI += "${@kiln_mainline_uris(d)}"

# Kiln's patches (git format-patch, for mainline) carry no Upstream-Status
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"

python __anonymous() {
    import os, re
    if not d.getVar('KILN_MAINLINE_BOARD'):
        raise bb.parse.SkipRecipe('KILN_MAINLINE_BOARD not set: no mainline kernel for this machine')
    src = d.getVar('KILN_SRC')
    buildsh = os.path.join(src or '', 'kernel-mainline/build.sh')
    if not src or not os.path.isfile(buildsh):
        raise bb.parse.SkipRecipe('KILN_SRC has no kernel-mainline/build.sh (the Kiln tree)')
    bb.parse.mark_dependency(d, buildsh)
    with open(buildsh) as f:
        text = f.read()
    for key, want in (('KVER', d.getVar('PV')),
                      ('KSHA256', d.getVarFlag('SRC_URI', 'sha256sum')),
                      ('FW_COMMIT', d.getVar('KILN_RTW8821C_FW_COMMIT')),
                      ('FW_SHA256', d.getVarFlag('SRC_URI', 'rtw8821c.sha256sum'))):
        m = re.search(r'^\s*%s=(\S+)' % key, text, re.M)
        have = m.group(1) if m else None
        if have != want:
            raise bb.parse.SkipRecipe('Kiln kernel-mainline/build.sh has %s=%s, this recipe %s' % (key, have, want))
}

# build.sh's make target; vmlinuz.bin is in arch/mips/boot
KERNEL_IMAGETYPE = "vmlinuz.bin"

# The tarball's SOURCE_DATE_EPOCH (its newest file) gives
# KBUILD_BUILD_TIMESTAMP; the fallback in kernel_do_compile's signature is
# pinned so a Kiln-derived value set elsewhere can't rebuild this kernel
REPRODUCIBLE_TIMESTAMP_ROOTFS = "1520598896"

# Start ${B} empty on every configure, as autotools/cmake/meson do with
# do_configure[cleandirs]. kernel.bbclass cleans ${B} only in do_unpack and
# its kernel_do_configure replaces base_do_configure (no CONFIGURESTAMPFILE
# clean). Without this a configure rerun for another reason (e.g. a new
# native tool) left Kbuild files like kernel/config_data.gz from the old
# tool in place, since Kbuild only remakes them when the command changes.
do_configure[cleandirs] += "${B}"

do_configure:prepend() {
	# CONFIG_EXTRA_FIRMWARE's files in the source tree (srctree-relative
	# EXTRA_FIRMWARE_DIR: no build path in /proc/config.gz, IKCONFIG is on)
	rm -rf ${S}/kiln-firmware
	install -d ${S}/kiln-firmware/rtw88
	install -m 0644 ${UNPACKDIR}/kiln-fw/rtw8821c_fw-${KILN_RTW8821C_FW_COMMIT}.bin ${S}/kiln-firmware/rtw88/rtw8821c_fw.bin
	install -m 0644 ${RECIPE_SYSROOT}${nonarch_base_libdir}/firmware/regulatory.db \
		${RECIPE_SYSROOT}${nonarch_base_libdir}/firmware/regulatory.db.p7s ${S}/kiln-firmware/

	# build.sh "config": ad5x_defconfig (from the series), kiln.config merged,
	# the firmware folder; kernel_do_configure then runs olddefconfig
	oe_runmake -C ${S} O=${B} ${KILN_MAINLINE_BOARD}_defconfig
	(cd ${B} && ${S}/scripts/kconfig/merge_config.sh -m -O ${B} ${B}/.config ${KILN_K}/kiln.config)
	${S}/scripts/config --file ${B}/.config --set-str EXTRA_FIRMWARE_DIR kiln-firmware
}

do_configure:append() {
	# build.sh "fragment check": an option of kiln.config that didn't
	# survive fails the build
	: > ${B}/kiln-fragment-check.txt
	while IFS= read -r line; do
		case "$line" in
		CONFIG_*=*) sym=${line%%=*}; want=${line#*=} ;;
		"# CONFIG_"*" is not set") sym=${line#\# }; sym=${sym%% *}; want=n ;;
		*) continue ;;
		esac
		have=$(grep -E "^$sym=" ${B}/.config | head -1 | cut -d= -f2- || true)
		[ -z "$have" ] && have=n
		[ "$want" = '""' ] && [ "$have" = n ] && continue
		[ "$have" = "$want" ] || echo "$sym: wanted $want, got $have" >> ${B}/kiln-fragment-check.txt
	done < ${KILN_K}/kiln.config
	if [ -s ${B}/kiln-fragment-check.txt ]; then
		bbfatal "kiln.config options not applied: $(tr '\n' ';' < ${B}/kiln-fragment-check.txt)"
	fi
}

do_compile:append() {
	# build.sh: the release string S00ad5x-kernel records and compares
	rel=$(cat ${B}/include/config/kernel.release)
	[ "$rel" = "${KILN_MAINLINE_RELEASE}" ] ||
		bbfatal "kernel release is '$rel', expected '${KILN_MAINLINE_RELEASE}'"
	echo "$rel" > ${B}/kiln-release

	# Kiln's mkuimage.py, unchanged, its header time = SOURCE_DATE_EPOCH
	python3 -c 'import os, runpy, sys, time; t = int(os.environ["SOURCE_DATE_EPOCH"]); time.time = lambda: t; sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0], run_name="__main__")' \
		${KILN_K}/tools/mkuimage.py \
		--load ${KILN_KERNEL_LOADADDR} --entry ${KILN_KERNEL_LOADADDR} \
		--name "Linux-${PV}-${KILN_MAINLINE_BOARD}" \
		${B}/${KERNEL_OUTPUT_DIR}/vmlinuz.bin ${B}/${KILN_MAINLINE_XIMAGE}

	size=$(stat -c %s ${B}/${KILN_MAINLINE_XIMAGE})
	bbnote "${KILN_MAINLINE_XIMAGE}: $size bytes, limit ${KILN_KERNEL_MAX_BYTES}"
	[ "$size" -le ${KILN_KERNEL_MAX_BYTES} ] ||
		bbfatal "${KILN_MAINLINE_XIMAGE} is $size bytes: more than the ${KILN_KERNEL_MAX_BYTES}-byte kernel slot"

	# build.sh: the zboot (bss cleared on entry, heap, stack) must end below
	# chainload's SAFE_MIN (physical end of the first LOAD segment; python3
	# for the arithmetic: bitbake's shell parser has no arithmetic expansion)
	${TARGET_PREFIX}readelf -lW ${B}/vmlinuz > ${B}/vmlinuz.phdrs
	top=$(python3 -c 'import sys; f = next(l.split() for l in sys.stdin if l.split()[:1] == ["LOAD"]); print((int(f[2], 16) & 0x1fffffff) + int(f[5], 16))' < ${B}/vmlinuz.phdrs)
	safe=$(python3 -c 'import sys; print(int(sys.argv[1], 0))' ${KILN_CHAINLOAD_SAFE_MIN})
	bbnote "zboot ends at $top (chainload SAFE_MIN $safe = ${KILN_CHAINLOAD_SAFE_MIN})"
	[ "$top" -le "$safe" ] ||
		bbfatal "zboot bss ends above chainload's SAFE_MIN"
}

do_install:append() {
	# ad5x-kernel-mainline.mk INSTALL_TARGET_CMDS
	install -D -m 0644 ${B}/${KILN_MAINLINE_XIMAGE} ${D}${nonarch_libdir}/ad5x/kernel-mainline/xImage
	install -D -m 0644 ${B}/kiln-release ${D}${nonarch_libdir}/ad5x/kernel-mainline/release
}

do_deploy:append() {
	install -m 0644 ${B}/${KILN_MAINLINE_XIMAGE} ${DEPLOYDIR}/${KILN_MAINLINE_XIMAGE}
	install -m 0644 ${B}/kiln-release ${DEPLOYDIR}/${KILN_MAINLINE_XIMAGE}.release
	install -m 0644 ${B}/.config ${DEPLOYDIR}/${KILN_MAINLINE_XIMAGE}.config
}

# Nothing under /boot from this kernel either
RRECOMMENDS:${KERNEL_PACKAGE_NAME}-base = ""

# What Buildroot's ad5x-kernel-mainline puts in the rootfs; chainload.ko
# and the 6.6 fallback come from ad5x-kernel66 (Buildroot: depends on
# AD5X_KERNEL66)
PACKAGES =+ "ad5x-kernel-mainline"
FILES:ad5x-kernel-mainline = "${nonarch_libdir}/ad5x/kernel-mainline"
RDEPENDS:ad5x-kernel-mainline = "ad5x-kernel66"
