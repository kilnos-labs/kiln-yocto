# Kiln's BusyBox: Buildroot 2026.02.3's package/busybox/busybox.config as
# the base (files/defconfig, what Kiln's Buildroot images start from), then
# Kiln's fragments (board/common/busybox.fragment and the board's,
# KILN_BUSYBOX_FRAGMENTS in the machine). OE's own .cfg fragments (init,
# mdev) are merged after these by busybox's do_configure.
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
KILN_BUSYBOX_FRAGMENTS ??= "${KILN_SRC}/buildroot/board/common/busybox.fragment"
do_prepare_config[file-checksums] += "${@' '.join(f + ':True' for f in d.getVar('KILN_BUSYBOX_FRAGMENTS').split()) if d.getVar('DISTRO') == 'kiln' else ''}"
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
