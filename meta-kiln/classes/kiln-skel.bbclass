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
	# Buildroot's dbus package (/var/lib/dbus -> /tmp/dbus: machine-id is
	# made at each boot) and skeleton (/var/lib/misc -> ../../tmp)
	if [ -d $v/lib/dbus ] && [ ! -L $v/lib/dbus ]; then
		rmdir $v/lib/dbus 2>/dev/null || bbwarn "kiln: /var/lib/dbus not empty, kept"
		[ -e $v/lib/dbus ] || ln -s /tmp/dbus $v/lib/dbus
	fi
	if [ -d $v/lib/misc ] && [ ! -L $v/lib/misc ]; then
		rmdir $v/lib/misc 2>/dev/null || bbwarn "kiln: /var/lib/misc not empty, kept"
		[ -e $v/lib/misc ] || ln -s ../../tmp $v/lib/misc
	fi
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

# OE's /etc/timestamp and /etc/version (rootfs_update_timestamp,
# rootfs_reproducible: the rootfs time, here the Kiln commit's date) are
# not in Buildroot's images and nothing in Kiln reads them; kept, they
# changed the recovery ID (and the content ID) with every Kiln commit, so
# a recovery with the same files counted as a new one. base-files'
# /etc/issue.net (a telnet banner with the distro version) isn't in
# Buildroot's images either and nothing serves it. Before the ID steps
# (kiln_recovery_id, kiln_content_id: :append, after every +=)
kiln_no_oe_stamps() {
	rm -f ${IMAGE_ROOTFS}/etc/timestamp ${IMAGE_ROOTFS}/etc/version ${IMAGE_ROOTFS}/etc/issue.net
}
IMAGE_PREPROCESS_COMMAND += "kiln_no_oe_stamps"
