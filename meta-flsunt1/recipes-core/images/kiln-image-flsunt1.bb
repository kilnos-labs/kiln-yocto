SUMMARY = "Kiln OS system image for the FLSUN T1 Pro (flsunt1_defconfig)"
DESCRIPTION = "The ext4 for one 1 GiB A/B slot of the card, with its kernel, device tree and \
boot script in /boot; kiln-flsunt1-card makes the card image and the update from it."
require recipes-core/images/kiln-image-flsun.inc
KILN_FLSUN_PACKAGES = "flsunt1-system kernel-image kernel-devicetree kernel-modules aic8800-sdio \
	${T1_BT_FIRMWARE}"
# USB Bluetooth adapters with a Realtek chip (BR2_PACKAGE_LINUX_FIRMWARE_
# RTL_87XX_BT and _88XX_BT)
T1_BT_FIRMWARE = "linux-firmware-rtl8723 linux-firmware-rtl8761 linux-firmware-rtl8812 \
	linux-firmware-rtl8821 linux-firmware-rtl8822 linux-firmware-rtl8851 linux-firmware-rtl8852"
COMPATIBLE_MACHINE = "flsunt1"

# /boot/zImage a file, not the kernel package's link to zImage-VERSION: the
# scripts copy it, U-Boot loads it by this name
do_rootfs[depends] += "virtual/kernel:do_deploy"
ROOTFS_POSTPROCESS_COMMAND:prepend = "t1_kernel t1_bt_firmware "
t1_kernel() {
	rm -f ${IMAGE_ROOTFS}/boot/zImage*
	install -m 0644 ${DEPLOY_DIR_IMAGE}/zImage ${IMAGE_ROOTFS}/boot/zImage
	[ -f ${IMAGE_ROOTFS}/boot/rv1109-flsun-t1pro.dtb ] || bbfatal "no device tree in /boot"
}
# OE packs the chips' Wi-Fi firmware with their Bluetooth firmware; the
# kernel has no driver for it
t1_bt_firmware() {
	f=${IMAGE_ROOTFS}${nonarch_base_libdir}/firmware
	rm -rf $f/rtlwifi $f/rtw88 $f/rtw89
	for n in rtl8723b_fw rtl8761bu_fw rtl8761bu_config rtl8822cu_fw rtl8851bu_fw rtl8852bu_fw; do
		[ -s $f/rtl_bt/$n.bin ] || bbfatal "no rtl_bt/$n.bin (linux-firmware)"
	done
}
# The RAM tool's tree (board/flsunt1/post-build.sh, BUILD_DIR/kiln-ram-root)
# has a device node: pseudo has to know the folder
PSEUDO_INCLUDE_PATHS .= ",${WORKDIR}/kiln-br-shim"
