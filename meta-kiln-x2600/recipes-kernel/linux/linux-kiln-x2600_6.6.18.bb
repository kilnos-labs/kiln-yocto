SUMMARY = "Ingenic X2600 SDK Linux 6.6 with Kiln's device trees and patches (Kiln OS kernel-ingenic66)"
DESCRIPTION = "The kernel the AD5X runs through chainload.ko: the same steps as \
Kiln's kernel-ingenic66/build.sh (buildroot/package/ad5x-kernel66). Installs \
/usr/lib/ad5x/kernel66/xImage and release (package ad5x-kernel66)."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

inherit kernel

COMPATIBLE_MACHINE = "^(ad5x|creator5)$"

# The SDK (Kiln buildroot/PINS INGENIC_SDK_URL / INGENIC_SDK_COMMIT; checked
# against PINS at parse time below). One commit, about 680 MB; only its
# kernel/kernel-6.6 tree is checked out.
KILN_SDK_COMMIT = "a98c2e1f22e4263ddd4153a4eca4db4dcfd2777b"
SRCREV = "${KILN_SDK_COMMIT}"
SRC_URI = "git://github.com/Llixuma/ingenic-linux-kernel6.6-x2000-v1.0-20250221.git;protocol=https;branch=main;subpath=kernel/kernel-6.6;destsuffix=kernel-6.6"
# kernel.bbclass moves this to STAGING_KERNEL_DIR (do_symlink_kernsrc)
S = "${UNPACKDIR}/kernel-6.6"

LINUX_VERSION = "6.6.18"
PV = "${LINUX_VERSION}+git"

# The Wi-Fi firmware build.sh builds in (CONFIG_EXTRA_FIRMWARE), from the
# same linux-firmware commit and with the same sha256 (FW_COMMIT/FW_SHA256
# in build.sh; checked at parse time below). OE's linux-firmware 20260410
# has the same file (sha256 checked 2026-12-15), but staging it would make
# that allarch recipe machine-specific.
KILN_RTW8821C_FW_COMMIT = "07338f9d33089aba6853cb7b3a1d9a8676c83580"
SRC_URI += "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/rtw88/rtw8821c_fw.bin?id=${KILN_RTW8821C_FW_COMMIT};downloadfilename=rtw8821c_fw-${KILN_RTW8821C_FW_COMMIT}.bin;name=rtw8821c;unpack=0;subdir=kiln-fw"
SRC_URI[rtw8821c.sha256sum] = "2ef409bc418549fcf294061dd0cae1fc22fd9da79b60524950b25de18732f3f0"
# regulatory.db + .p7s for the built-in cfg80211 (build.sh REGDB_DIR)
DEPENDS += "wireless-regdb"
# Host tools of the build: kconfig, certs/extract-cert (SYSTEM_TRUSTED_KEYRING
# is on in the SDK defconfig)
DEPENDS += "flex-native bison-native openssl-native"
# gzip from the recipe's own native sysroot at every compile: do_deploy
# brings gzip-native (pigz, kernel.bbclass) into the same sysroot, so a
# do_compile that ran after an earlier do_deploy used pigz and a fresh one
# the host's GNU gzip: other compressed bytes (the SDK zImage's gzip -v9f payload)
DEPENDS += "gzip-native"

# Kiln's files (KILN_SRC, the kas checkout of the Kiln tree), checksummed
# file by file: a Kiln commit that doesn't touch them doesn't rebuild the
# kernel.
FILESEXTRAPATHS:prepend := "${KILN_SRC}/kernel-ingenic66:${KILN_SRC}:"
KILN_KERNEL_BOARD ??= "ad5x"
KILN_KERNEL_MCU ??= "0"
KILN_KERNEL_TAG = "${@'c5' if d.getVar('KILN_KERNEL_BOARD') == 'creator5' else ('ad5x' if d.getVar('KILN_KERNEL_BOARD') == 'ad5x' else '')}"
KILN_KERNEL_FRAGMENTS = "${@'ad5x.config creator5.config' if d.getVar('KILN_KERNEL_BOARD') == 'creator5' else 'ad5x.config'}"
KILN_KERNEL_DTS = "${@'x2600/creator5-mcu.dts' if d.getVar('KILN_KERNEL_BOARD') == 'creator5' and d.getVar('KILN_KERNEL_MCU') == '1' else 'x2600/%s.dts' % d.getVar('KILN_KERNEL_BOARD')}"
KILN_KERNEL_SERIES = "6.6"
# build.sh EXPECT_RELEASE: what S00ad5x-kernel records and compares
KILN_KERNEL_RELEASE = "${LINUX_VERSION}-rt23-${KILN_KERNEL_TAG}"
KILN_KERNEL_XIMAGE = "xImage-${KILN_KERNEL_BOARD}-${KILN_KERNEL_SERIES}"
KILN_KERNEL_LOADADDR ??= "0x80f00000"
KILN_KERNEL_MAX_BYTES ??= "8388608"
KILN_K = "${UNPACKDIR}/kiln"

def kiln_kernel66_uris(d):
    """build.sh's inputs: every *.dts/*.dtsi (the board files include the
    shared ones), the panel driver, the fragments, patches/shared then
    patches/<board>, and Kiln's mkuimage.py."""
    import glob, os
    top = os.path.join(d.getVar('KILN_SRC') or '', 'kernel-ingenic66')
    rel = []
    for pat in ('*.dts', '*.dtsi'):
        rel += sorted(os.path.basename(p) for p in glob.glob(os.path.join(top, pat)))
    rel.append('panel-kx070.c')
    rel += d.getVar('KILN_KERNEL_FRAGMENTS').split()
    for sub in ('shared', d.getVar('KILN_KERNEL_BOARD')):
        rel += sorted('patches/%s/%s' % (sub, os.path.basename(p))
                      for p in glob.glob(os.path.join(top, 'patches', sub, '*.patch')))
    rel.append('kernel-mainline/tools/mkuimage.py')
    return ' '.join('file://%s;subdir=kiln' % r for r in rel)
SRC_URI += "${@kiln_kernel66_uris(d)}"

# GCC 15 (Wrynose; Buildroot has GCC 14), after Kiln's patches:
# - 0001: upstream 0f4ae7c6 (mainline 6.16, marked for stable): the MIPS vDSO
#   builds without the kernel's -std=gnu11 and fails under GCC 15's C23
#   default (bool/false keywords). The rest of the 6.6 tree that builds
#   for this config takes -std from KBUILD_CFLAGS (boot/compressed and the
#   SDK's boot/zcompressed filter it, host tools get -std=gnu11 in
#   HOSTCFLAGS); efi/libstub and hid-bpf, which set their own flags, are
#   not built for MIPS / this config.
# - 0002: no -Werror for the SDK's module_drivers, so a warning GCC 15 adds
#   can't stop the build (same object code).
# - 0003: the SDK's zImage stores vmlinux.bin's build time in its gzip
#   header (gzip -v9f); with this, SOURCE_DATE_EPOCH's (reproducible xImage)
SRC_URI += "file://0001-mips-Add-std-flag-specified-in-KBUILD_CFLAGS-to-vdso-CFLAGS.patch \
            file://0002-module_drivers-warnings-are-not-errors.patch \
            file://0003-MIPS-zcompressed-gzip-header-time-from-SOURCE_DATE_EPOCH.patch"

# Kiln's patches carry no Upstream-Status (Buildroot doesn't ask for one):
# a warning, not a failed build (as meta-kiln's kiln-patches.bbclass)
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"

python __anonymous() {
    import os, re
    src = d.getVar('KILN_SRC')
    if not src or not os.path.isdir(os.path.join(src, 'kernel-ingenic66')):
        raise bb.parse.SkipRecipe('KILN_SRC has no kernel-ingenic66 (the Kiln tree)')
    if not d.getVar('KILN_KERNEL_TAG'):
        raise bb.parse.SkipRecipe('KILN_KERNEL_BOARD "%s": not ad5x or creator5' % d.getVar('KILN_KERNEL_BOARD'))
    # The pins must be Kiln's: a Kiln bump skips this recipe (with this
    # reason) until the recipe follows, instead of building another kernel
    def kv(path, key):
        bb.parse.mark_dependency(d, path)
        try:
            with open(path) as f:
                m = re.search(r'^%s=(\S+)' % key, f.read(), re.M)
        except OSError:
            return None
        return m.group(1) if m else None
    pins = os.path.join(src, 'buildroot/PINS')
    buildsh = os.path.join(src, 'kernel-ingenic66/build.sh')
    for path, key, want in ((pins, 'INGENIC_SDK_COMMIT', d.getVar('KILN_SDK_COMMIT')),
                            (buildsh, 'FW_COMMIT', d.getVar('KILN_RTW8821C_FW_COMMIT')),
                            (buildsh, 'FW_SHA256', d.getVarFlag('SRC_URI', 'rtw8821c.sha256sum'))):
        have = kv(path, key)
        if have != want:
            raise bb.parse.SkipRecipe('Kiln %s has %s=%s, this recipe %s' % (os.path.relpath(path, src), key, have, want))
}

# build.sh's HOSTCFLAGS (the SDK's host tools), after OE's own
KILN_KERNEL_HOSTCFLAGS = "-Wno-error=incompatible-pointer-types -std=gnu11"
EXTRA_OEMAKE += 'HOSTCFLAGS="${BUILD_CFLAGS} ${KILN_KERNEL_HOSTCFLAGS}"'

# zImage lands in arch/mips/boot/compressed (the SDK's arch/mips/Makefile)
KERNEL_OUTPUT_DIR = "arch/mips/boot/compressed"

# KBUILD_BUILD_TIMESTAMP comes from SOURCE_DATE_EPOCH (the SDK commit's
# date, from the git checkout). kernel_do_compile's fallback is
# REPRODUCIBLE_TIMESTAMP_ROOTFS, which is in the task signature: pinned here
# to the same date, so a Kiln-derived value set elsewhere can never rebuild
# the kernel (TRIAL.md, Neptune: kernel rebuilt at each Kiln commit).
REPRODUCIBLE_TIMESTAMP_ROOTFS = "1766285606"

# Start ${B} empty on every configure, as autotools/cmake/meson do with
# do_configure[cleandirs]. kernel.bbclass cleans ${B} only in do_unpack and
# its kernel_do_configure replaces base_do_configure (no CONFIGURESTAMPFILE
# clean). Without this a configure rerun for another reason (e.g. a new
# native tool) left Kbuild files like kernel/config_data.gz from the old
# tool in place, since Kbuild only remakes them when the command changes.
do_configure[cleandirs] += "${B}"

do_configure:prepend() {
	# build.sh "sync board files"
	install -m 0644 ${KILN_K}/*.dts ${KILN_K}/*.dtsi ${S}/module_drivers/dts/x2600/
	install -m 0644 ${KILN_K}/panel-kx070.c ${S}/module_drivers/drivers/video/fbdev/ingenic/displays/

	# CONFIG_EXTRA_FIRMWARE's files, in the source tree: a relative
	# EXTRA_FIRMWARE_DIR (srctree-relative) keeps TMPDIR out of the config
	rm -rf ${S}/kiln-firmware
	install -d ${S}/kiln-firmware/rtw88
	install -m 0644 ${UNPACKDIR}/kiln-fw/rtw8821c_fw-${KILN_RTW8821C_FW_COMMIT}.bin ${S}/kiln-firmware/rtw88/rtw8821c_fw.bin
	install -m 0644 ${RECIPE_SYSROOT}${nonarch_base_libdir}/firmware/regulatory.db \
		${RECIPE_SYSROOT}${nonarch_base_libdir}/firmware/regulatory.db.p7s ${S}/kiln-firmware/

	# build.sh "config": defconfig, fragments merged (merge only), the
	# firmware folder, the board's device tree; kernel_do_configure then runs
	# olddefconfig
	oe_runmake -C ${S} O=${B} x2600_halley7_linux_defconfig
	frags=""
	for f in ${KILN_KERNEL_FRAGMENTS}; do frags="$frags ${KILN_K}/$f"; done
	(cd ${B} && ${S}/scripts/kconfig/merge_config.sh -m -O ${B} ${B}/.config $frags)
	${S}/scripts/config --file ${B}/.config --set-str EXTRA_FIRMWARE_DIR kiln-firmware
	${S}/scripts/config --file ${B}/.config --set-str DT_X2600_MODULE_BASE_DTS_FILE ${KILN_KERNEL_DTS}
}

do_configure:append() {
	# build.sh "fragment check": every fragment option as asked (the last
	# value of each symbol wins). build.sh only reports; so does this.
	frags=""
	for f in ${KILN_KERNEL_FRAGMENTS}; do frags="$frags ${KILN_K}/$f"; done
	: > ${B}/kiln-fragment-check.txt
	cat $frags | awk '
		/^CONFIG_[A-Za-z0-9_]+=/ { k = $0; sub(/=.*/, "", k) }
		/^# CONFIG_[A-Za-z0-9_]+ is not set/ { k = $2 }
		k != "" { last[k] = $0; if (!(k in seen)) { seen[k] = 1; order[++n] = k } k = "" }
		END { for (i = 1; i <= n; i++) print last[order[i]] }' |
	while IFS= read -r line; do
		case "$line" in
		CONFIG_*=*) sym=${line%%=*}; want=${line#*=} ;;
		*) sym=${line#\# }; sym=${sym%% *}; want=n ;;
		esac
		have=$(grep -E "^$sym=" ${B}/.config | head -1 | cut -d= -f2- || true)
		[ -z "$have" ] && have=n
		[ "$want" = '""' ] && [ "$have" = n ] && continue
		[ "$have" = "$want" ] || echo "$sym: wanted $want, got $have" >> ${B}/kiln-fragment-check.txt
	done
	if [ -s ${B}/kiln-fragment-check.txt ]; then
		bbwarn "fragment options not applied (as build.sh reports): $(tr '\n' ';' < ${B}/kiln-fragment-check.txt)"
	fi
	grep -qx "CONFIG_DT_X2600_MODULE_BASE_DTS_FILE=\"${KILN_KERNEL_DTS}\"" ${B}/.config ||
		bbfatal "device tree is not ${KILN_KERNEL_DTS}"
}

do_compile:append() {
	# build.sh: the release string S00ad5x-kernel compares
	rel=$(cat ${B}/include/config/kernel.release)
	[ "$rel" = "${KILN_KERNEL_RELEASE}" ] ||
		bbfatal "kernel release is '$rel', expected '${KILN_KERNEL_RELEASE}'"

	# build.sh "uImage": Kiln's mkuimage.py, unchanged, with its header
	# time set to SOURCE_DATE_EPOCH (it writes time.time(), which makes
	# every Buildroot xImage differ)
	python3 -c 'import os, runpy, sys, time; t = int(os.environ["SOURCE_DATE_EPOCH"]); time.time = lambda: t; sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0], run_name="__main__")' \
		${KILN_K}/kernel-mainline/tools/mkuimage.py \
		--load ${KILN_KERNEL_LOADADDR} --entry ${KILN_KERNEL_LOADADDR} \
		--name "Linux-${KILN_KERNEL_SERIES}-${KILN_KERNEL_BOARD}" \
		${B}/${KERNEL_OUTPUT_DIR}/zImage ${B}/${KILN_KERNEL_XIMAGE}

	size=$(stat -c %s ${B}/${KILN_KERNEL_XIMAGE})
	bbnote "${KILN_KERNEL_XIMAGE}: $size bytes, limit ${KILN_KERNEL_MAX_BYTES}"
	[ "$size" -le ${KILN_KERNEL_MAX_BYTES} ] ||
		bbfatal "${KILN_KERNEL_XIMAGE} is $size bytes: more than the ${KILN_KERNEL_MAX_BYTES}-byte kernel slot"
	echo "$rel" > ${B}/kiln-release
}

do_install:append() {
	# ad5x-kernel66.mk INSTALL_TARGET_CMDS (chainload.ko: ad5x-chainload)
	install -D -m 0644 ${B}/${KILN_KERNEL_XIMAGE} ${D}${nonarch_libdir}/ad5x/kernel66/xImage
	install -D -m 0644 ${B}/kiln-release ${D}${nonarch_libdir}/ad5x/kernel66/release
}

do_deploy:append() {
	install -m 0644 ${B}/${KILN_KERNEL_XIMAGE} ${DEPLOYDIR}/${KILN_KERNEL_XIMAGE}
	install -m 0644 ${B}/kiln-release ${DEPLOYDIR}/${KILN_KERNEL_XIMAGE}.release
	install -m 0644 ${B}/.config ${DEPLOYDIR}/${KILN_KERNEL_XIMAGE}.config
}

# What Buildroot's ad5x-kernel66 puts in the rootfs. The kernel's own
# packages (kernel-image-zimage in /boot, kernel-module-*) stay out of the
# image unless it asks for them. ad5x.config turns CONFIG_MODULES off (Kiln
# 78cf80d5), so there are no module packages now; kernel.bbclass splits
# any that a later config builds into kernel-module-*.
# Nothing under /boot: the image's kernel is the xImage. Without this, any
# kernel-module-* package would pull /boot/zImage-* in through kernel-base's
# RRECOMMENDS (kernel.bbclass sets it with ?=).
RRECOMMENDS:${KERNEL_PACKAGE_NAME}-base = ""

PACKAGES =+ "ad5x-kernel66"
FILES:ad5x-kernel66 = "${nonarch_libdir}/ad5x/kernel66"
RDEPENDS:ad5x-kernel66 = "ad5x-chainload"
