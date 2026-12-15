# Buildroot's rcS/rcK over BusyBox's (buildroot-initscripts-skel)
kiln_skel() {
	k=${IMAGE_ROOTFS}${datadir}/buildroot-initscripts
	[ -d $k ] || return 0
	install -m 0755 $k/rcS $k/rcK ${IMAGE_ROOTFS}/etc/init.d/
	[ "${KILN_SKEL_FSTAB}" != 1 ] || install -m 0644 $k/fstab ${IMAGE_ROOTFS}/etc/fstab
	[ "${KILN_SKEL_INIT}" != 1 ] || install -m 0755 $k/cpio-init ${IMAGE_ROOTFS}/init
	rm -rf $k
}
KILN_SKEL_FSTAB ??= "0"
KILN_SKEL_INIT ??= "0"
