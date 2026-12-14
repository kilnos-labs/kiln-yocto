# Kiln's BusyBox: Buildroot 2026.02.3's package/busybox/busybox.config as
# the base (files/defconfig, what Kiln's Buildroot images start from), then
# Kiln's fragments (board/common/busybox.fragment and the board's,
# KILN_BUSYBOX_FRAGMENTS in the machine). OE's own .cfg fragments (init,
# mdev) are merged after these by busybox's do_configure.
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
KILN_BUSYBOX_FRAGMENTS ??= "${KILN_SRC}/buildroot/board/common/busybox.fragment"
do_prepare_config[file-checksums] += "${@' '.join(f + ':True' for f in d.getVar('KILN_BUSYBOX_FRAGMENTS').split())}"
do_prepare_config:append() {
	for f in ${KILN_BUSYBOX_FRAGMENTS}; do
		cat $f >> ${S}/.config
	done
}
