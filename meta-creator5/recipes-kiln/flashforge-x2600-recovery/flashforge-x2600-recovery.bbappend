# The Creator 5's recovery carries Kiln's 6.6 (creator5_recovery_defconfig:
# BR2_PACKAGE_AD5X_KERNEL66=y), so flashforge-x2600-recovery.mk's
# FLASHFORGE_X2600_RECOVERY_INSTALL_KERNEL66 applies: S00ad5x-recovery-kernel
# (chainloads the 6.6 from p1's stock 5.10 first thing), the main OS's
# lib/chainload.sh, and usr/lib/ad5x-recovery/kernel.conf from the printer's
# device.toml (chainload_cmdline, vendor_kernel_runs_recovery). The family
# layer's recipe is the AD5X's (no 6.6 in its recovery): this adds the step for the
# Creator 5 only
SRC_URI:append:creator5 = " file://buildroot/board/common/kiln_device.py \
	file://buildroot/board/${KILN_PRINTER}/device.toml \
	file://klipper/common/features.toml \
	file://buildroot/platform/x2600/"
# kiln_device.py with the native Python (no python3native inherit: that
# would change the AD5X's signature too)
DEPENDS:append:creator5 = " python3-native"
do_install:append:creator5() {
	install -D -m 0755 ${P_}/kernel66/S00ad5x-recovery-kernel ${D}${sysconfdir}/init.d/S00ad5x-recovery-kernel
	install -D -m 0644 ${F_}/lib/chainload.sh ${D}/usr/lib/ad5x/chainload.sh
	get="${STAGING_BINDIR_NATIVE}/python3-native/python3 ${S}/buildroot/board/common/kiln_device.py get ${S}/buildroot/board/${KILN_PRINTER}/device.toml"
	c=$($get chainload_cmdline)
	r=$($get vendor_kernel_runs_recovery)
	case "$c" in *\'*) bbfatal "chainload_cmdline: no ' in it" ;; esac
	printf "# %s's (board/%s/device.toml; S00ad5x-recovery-kernel)\nCHAINLOAD_CMDLINE='%s'\nSTOCK_RUNS_RECOVERY=%s\n" \
		${KILN_PRINTER} ${KILN_PRINTER} "$c" "$r" > ${D}/usr/lib/ad5x-recovery/kernel.conf
	[ "$c" = "fbcon=rotate:3" ] && [ "$r" = false ] ||
		bbfatal "kernel.conf: '$c' '$r', board/creator5/device.toml has fbcon=rotate:3 and false"
}
# The content depends on the printer: one package per machine (the
# recipe's tune-arch package stays the AD5X's)
PACKAGE_ARCH:creator5 = "${MACHINE_ARCH}"
