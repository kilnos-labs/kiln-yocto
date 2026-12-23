# Kiln's BusyBox: Buildroot 2026.02.3's package/busybox/busybox.config as
# the base (files/defconfig, what Kiln's Buildroot images start from), then
# Kiln's fragments (board/common/busybox.fragment and the board's,
# KILN_BUSYBOX_FRAGMENTS in the machine). OE's own .cfg fragments (init,
# mdev) are merged after these by busybox's do_configure.
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
KILN_BUSYBOX_FRAGMENTS ??= "${KILN_SRC}/buildroot/board/common/busybox.fragment"
# On do_configure, the task: do_prepare_config is a shell function it calls,
# and file-checksums on a function count for nothing
do_configure[file-checksums] += "${@' '.join(f + ':True' for f in d.getVar('KILN_BUSYBOX_FRAGMENTS').split()) if d.getVar('DISTRO') == 'kiln' else ''}"
do_prepare_config:append:kiln() {
	# BusyBox's kconfig keeps the first of two lines for a symbol: drop the
	# base config's line before appending the fragment's
	for f in ${KILN_BUSYBOX_FRAGMENTS}; do
		for sym in $(sed -n 's/^\(CONFIG_[A-Za-z0-9_]*\)=.*/\1/p; s/^# \(CONFIG_[A-Za-z0-9_]*\) is not set$/\1/p' $f); do
			sed -i -e "/^$sym=/d" -e "/^# $sym is not set\$/d" ${S}/.config
		done
		cat $f >> ${S}/.config
	done
}

# syslogd/klogd: OE puts their links in busybox-syslog with its own init
# script and configs. Kiln's images start them with Buildroot's S01syslogd/
# S02klogd (buildroot-initscripts) and no /etc/syslog.conf, as Buildroot's
# busybox: busybox-syslog keeps only the links
INITSCRIPT_PACKAGES:remove:kiln = "${PN}-syslog"
CONFFILES:${PN}-syslog:kiln = ""
# no files of its own left, only the alternatives (links) it sets up
ALLOW_EMPTY:${PN}-syslog:kiln = "1"
do_install:append:kiln() {
	rm -f ${D}${sysconfdir}/init.d/syslog ${D}${sysconfdir}/syslog-startup.conf \
		${D}${sysconfdir}/syslog.conf ${D}${sysconfdir}/default/busybox-syslog
	rmdir ${D}${sysconfdir}/default 2>/dev/null || true
}
