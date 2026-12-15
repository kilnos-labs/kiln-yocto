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

# Buildroot's skeleton /var (system/skeleton): on a read-only root the
# variable folders are links into /tmp; OE's /var/volatile is never mounted
# by Kiln's rcS. An IMAGE_PREPROCESS_COMMAND: after OE's own rootfs steps
# (opkg's cache in /var/cache, read_only_rootfs_hook)
kiln_var_layout() {
	v=${IMAGE_ROOTFS}/var
	for d in cache log spool tmp; do
		if [ -d $v/$d ] && [ ! -L $v/$d ] && [ -n "$(ls -A $v/$d)" ]; then
			bbwarn "kiln: /var/$d not empty, its files are dropped: $(ls -A $v/$d | tr '\n' ' ')"
		fi
		rm -rf $v/$d && ln -s ../tmp $v/$d
	done
	ln -sfn ../run/lock $v/lock
	ln -sfn ../run $v/run
	for d in backups local volatile; do
		if [ -d $v/$d ]; then
			rmdir $v/$d/* 2>/dev/null || true
			rmdir $v/$d 2>/dev/null || bbwarn "kiln: /var/$d not empty, kept"
		fi
	done
}
IMAGE_PREPROCESS_COMMAND += "kiln_var_layout"
