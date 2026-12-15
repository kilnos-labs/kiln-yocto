SUMMARY = "Kiln OS main image for the Elegoo Neptune 4 Max (trial)"
LICENSE = "MIT"
inherit kiln-image

# neptune4max_defconfig's packages (TRIAL.md, parity table)
IMAGE_INSTALL = " \
	kernel-image kernel-devicetree \
	busybox busybox-udhcpc eudev kmod \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	kiln-users kiln-system neptune4max-system neptune4max-mcu-firmware \
	dropbear sudo iproute2 iw wpa-supplicant wpa-supplicant-cli wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-resize2fs e2fsprogs-mke2fs e2fsprogs-tune2fs \
	dosfstools util-linux util-linux-sfdisk util-linux-partx squashfs-tools \
	ca-certificates tzdata chrony chronyc git curl nginx ustreamer rt-tests numactl stm32flash \
	python3-modules python3-numpy python3-can python3-aiodns python3-brotli klipper moonraker \
	fluidd mainsail display-connector \
	linux-firmware-bcm43430 linux-firmware-cypress-license \
"

# The recovery this image carries (board/neptune4max/post-build.sh,
# N4M_RECOVERY): built first, in multiconfig recovery
do_rootfs[mcdepends] = "mc::recovery:kiln-image-neptune4max-recovery:do_image_complete"
KILN_POST_BUILD_ENV = "N4M_RECOVERY=${WORKDIR}/kiln-recovery-shim"
ROOTFS_POSTPROCESS_COMMAND:prepend = "kiln_recovery_shim "
kiln_recovery_shim() {
	rm -rf ${WORKDIR}/kiln-recovery-shim && mkdir -p ${WORKDIR}/kiln-recovery-shim/images
	cp -R ${KILN_RECOVERY_TMPDIR}/deploy/images/${MACHINE}/neptune-recovery \
		${WORKDIR}/kiln-recovery-shim/images/neptune-recovery
}
