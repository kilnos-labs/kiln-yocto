# The kernel builds the AP6212's (BCM43430A1) firmware into its image
# (board/neptune4max/linux/wifi.config, CONFIG_EXTRA_FIRMWARE): stage only
# those files for it (linux-firmware stages no firmware by default).
sysroot_stage_all:append:neptune4max() {
	install -d ${SYSROOT_DESTDIR}${nonarch_base_libdir}/firmware/brcm
	for f in brcmfmac43430-sdio.bin brcmfmac43430-sdio.AP6212.txt brcmfmac43430-sdio.clm_blob; do
		cp -L ${D}${nonarch_base_libdir}/firmware/brcm/$f ${SYSROOT_DESTDIR}${nonarch_base_libdir}/firmware/brcm/
	done
}
