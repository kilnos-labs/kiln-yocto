SUMMARY = "The Snapmaker U1's boot picker: the initramfs in Kiln OS's kernel"
DESCRIPTION = "Starts one of Kiln OS's systems inside the printer's A/B slot \
(package/snapmakeru1-system: initramfs/init, u1-boot.sh). The kernel's modules \
are in it for a system image made for another kernel."
LICENSE = "MIT"
inherit image

PACKAGE_INSTALL = "busybox e2fsprogs-e2fsck kernel-modules"
IMAGE_INSTALL = ""
IMAGE_FEATURES = ""
IMAGE_LINGUAS = ""
IMAGE_FSTYPES = "${INITRAMFS_FSTYPES}"
IMAGE_NAME_SUFFIX = ""
IMAGE_ROOTFS_EXTRA_SPACE = "0"
COMPATIBLE_MACHINE = "snapmakeru1"
IMAGE_CLASSES:remove = "kiln-rootfs-smoke"

P_ = "${KILN_SRC}/buildroot/package/snapmakeru1-system"
do_rootfs[file-checksums] += "${P_}/initramfs/init:True ${P_}/rootfs/usr/lib/kiln/u1-boot.sh:True"
ROOTFS_POSTPROCESS_COMMAND += "u1_picker"
u1_picker() {
	install -m 0755 ${P_}/initramfs/init ${IMAGE_ROOTFS}/init
	install -D -m 0644 ${P_}/rootfs/usr/lib/kiln/u1-boot.sh ${IMAGE_ROOTFS}/usr/lib/kiln/u1-boot.sh
	mkdir -p ${IMAGE_ROOTFS}/new ${IMAGE_ROOTFS}/userdata ${IMAGE_ROOTFS}/proc ${IMAGE_ROOTFS}/sys ${IMAGE_ROOTFS}/dev
}
# KILN_U1_BOOT_EPOCH (machine conf): one kernel image while its inputs stay
REPRODUCIBLE_TIMESTAMP_ROOTFS = "${KILN_U1_BOOT_EPOCH}"
