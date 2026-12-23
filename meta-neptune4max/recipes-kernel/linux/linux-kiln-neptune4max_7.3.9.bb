SUMMARY = "Mainline Linux for the Neptune 4 Max (Kiln OS board/neptune4max/linux)"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

inherit kernel

# board/neptune4max/linux: no patches for 7.3 (patches/7.3/README: empty
# since Kiln's decision 0009), nothing to rebase. 7.3.9 (2026-12-14), ahead
# of Kiln's Buildroot (7.3.4, patches/neptune4max/linux/linux.hash); the
# hash is kernel.org's v7.x/sha256sums.asc line
SRC_URI = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${PV}.tar.xz"
SRC_URI[sha256sum] = "0b4e36affa68dcfe85fee4575e1760060fbf5d47b1794d63f9509c1a5dcc34ae"
S = "${UNPACKDIR}/linux-${PV}"

COMPATIBLE_MACHINE = "neptune4max"
LINUX_VERSION = "${PV}"
KERNEL_VERSION_SANITY_SKIP = "1"

KILN_BOARD = "${KILN_SRC}/buildroot/board/neptune4max"
# Buildroot's order: custom config, then the fragments (defconfig line:
# tuning, wifi, kernel-7.3)
KILN_KCONFIG = "${KILN_BOARD}/linux/neptune.config"
# The recovery (multiconfig neptune4max-recovery) leaves wifi.config out, as
# neptune4max_recovery_defconfig
KILN_KFRAGMENT_NAMES ??= "tuning wifi kernel-7.3"
KILN_KFRAGMENTS = "${@' '.join('${KILN_BOARD}/linux/%s.config' % n for n in d.getVar('KILN_KFRAGMENT_NAMES').split())}"
do_configure[file-checksums] += "${KILN_KCONFIG}:True ${KILN_BOARD}/linux/tuning.config:True ${KILN_BOARD}/linux/wifi.config:True ${KILN_BOARD}/linux/kernel-7.3.config:True ${KILN_BOARD}/linux/check-config.sh:True"
do_configure[file-checksums] += "${KILN_BOARD}/dts/rockchip/n4plus-n4max-v1.1-2.0.dts:True ${KILN_BOARD}/dts/rockchip/rk3328-neptune.dtsi:True"
DEPENDS += "kiln-firmware-ap6212 wireless-regdb"
# gzip from the recipe's own native sysroot at every compile: do_deploy
# brings gzip-native (pigz, kernel.bbclass) into the same sysroot, so a
# do_compile that ran after an earlier do_deploy used pigz and a fresh one
# the host's GNU gzip: other compressed bytes (IKCONFIG's kernel_config_data)
DEPENDS += "gzip-native"

# Start ${B} empty on every configure, as autotools/cmake/meson do with
# do_configure[cleandirs]. kernel.bbclass cleans ${B} only in do_unpack and
# its kernel_do_configure replaces base_do_configure (no CONFIGURESTAMPFILE
# clean). Without this a configure rerun for another reason (e.g. a new
# native tool) left Kbuild files like kernel/config_data.gz from the old
# tool in place, since Kbuild only remakes them when the command changes.
do_configure[cleandirs] += "${B}"

do_configure:prepend() {
	# The board's device tree (BR2_LINUX_KERNEL_CUSTOM_DTS_DIR)
	cp ${KILN_BOARD}/dts/rockchip/*.dts* ${S}/arch/arm64/boot/dts/rockchip/
	cp ${KILN_KCONFIG} ${UNPACKDIR}/defconfig
	cat ${KILN_KFRAGMENTS} >> ${UNPACKDIR}/defconfig
}
do_configure:append() {
	# wifi.config builds the AP6212 firmware into the image: from the
	# sysroot (kiln-firmware-ap6212), as Buildroot's target/lib/firmware
	# (copied into the source tree: a relative path keeps TMPDIR out of
	# /boot/config)
	rm -rf ${S}/kiln-firmware && cp -RL ${RECIPE_SYSROOT}${nonarch_base_libdir}/firmware ${S}/kiln-firmware
	if grep -q '^CONFIG_EXTRA_FIRMWARE_DIR=' ${B}/.config; then
		sed -i 's|^CONFIG_EXTRA_FIRMWARE_DIR=.*|CONFIG_EXTRA_FIRMWARE_DIR="kiln-firmware"|' ${B}/.config
		oe_runmake -C ${S} O=${B} olddefconfig
	fi
	# neptune4max-system's check (the main image's kernel only)
	if [ "${KILN_VARIANT}" != recovery ]; then
		${KILN_BOARD}/linux/check-config.sh ${B}/.config
	fi
}
