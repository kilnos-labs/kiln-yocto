SUMMARY = "Kiln OS system image for the FLSUN T1 Pro (flsunt1_defconfig)"
DESCRIPTION = "The ext4 for one 1 GiB A/B slot of the card, with its kernel, device tree and \
boot script in /boot; kiln-flsunt1-card makes the card image and the update from it."
require recipes-core/images/kiln-image-flsun.inc
KILN_FLSUN_PACKAGES = "flsunt1-system kernel-image kernel-devicetree kernel-modules aic8800-sdio"
COMPATIBLE_MACHINE = "flsunt1"

# /boot/zImage a file, not the kernel package's link to zImage-VERSION: the
# scripts copy it, U-Boot loads it by this name
do_rootfs[depends] += "virtual/kernel:do_deploy"
ROOTFS_POSTPROCESS_COMMAND:prepend = "t1_kernel "
t1_kernel() {
	rm -f ${IMAGE_ROOTFS}/boot/zImage*
	install -m 0644 ${DEPLOY_DIR_IMAGE}/zImage ${IMAGE_ROOTFS}/boot/zImage
	[ -f ${IMAGE_ROOTFS}/boot/rv1109-flsun-t1pro.dtb ] || bbfatal "no device tree in /boot"
}
# The RAM tool's tree (board/flsunt1/post-build.sh, BUILD_DIR/kiln-ram-root)
# has a device node: pseudo has to know the folder
PSEUDO_INCLUDE_PATHS .= ",${WORKDIR}/kiln-br-shim"
