SUMMARY = "Wi-Fi firmware of the Neptune 4 Max's AP6212 (BCM43430A1), for its kernel"
DESCRIPTION = "The three files the kernel builds into its image \
(board/neptune4max/linux/wifi.config, CONFIG_EXTRA_FIRMWARE), staged in the sysroot \
for linux-kiln-neptune4max. No package: the image's own copy is OE's \
linux-firmware-bcm43430."
HOMEPAGE = "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git"
# WHENCE, "Driver: brcmfmac"; the same licence OE's linux-firmware-bcm43430 has
LICENSE = "Firmware-cypress"
NO_GENERIC_LICENSE[Firmware-cypress] = "LICENCE.cypress"
LIC_FILES_CHKSUM = "file://LICENCE.cypress;md5=48cd9436c763bf873961f9ed7b5c147b"

# A recipe of its own: OE's linux-firmware is allarch and shared by every
# machine, and stages nothing; staging these files there changed its signature
# for this printer. The same tarball as OE's linux-firmware: move both together
SRC_URI = "${KERNELORG_MIRROR}/linux/kernel/firmware/linux-firmware-${PV}.tar.xz;unpack=0"
SRC_URI[sha256sum] = "b7812ed6d59f6b09ecceddaa0be842a7e82a79cc0e46ca60478a4ebf02f1e178"
S = "${UNPACKDIR}/linux-firmware-${PV}"

COMPATIBLE_MACHINE = "neptune4max"
PACKAGE_ARCH = "${MACHINE_ARCH}"
INHIBIT_DEFAULT_DEPS = "1"
inherit nopackages

# These files only, not the whole tarball (brcm/*.bin and *.clm_blob are links
# WHENCE describes, made in do_install)
unpack_ap6212() {
	tar -xJf ${UNPACKDIR}/linux-firmware-${PV}.tar.xz -C ${UNPACKDIR} \
		linux-firmware-${PV}/LICENCE.cypress \
		linux-firmware-${PV}/cypress/cyfmac43430-sdio.bin \
		linux-firmware-${PV}/cypress/cyfmac43430-sdio.clm_blob \
		linux-firmware-${PV}/brcm/brcmfmac43430-sdio.AP6212.txt
	rm -f ${UNPACKDIR}/linux-firmware-${PV}.tar.xz
}
do_unpack[postfuncs] =+ "unpack_ap6212"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
	d=${D}${nonarch_base_libdir}/firmware/brcm
	install -d $d
	install -m 0644 ${S}/cypress/cyfmac43430-sdio.bin $d/brcmfmac43430-sdio.bin
	install -m 0644 ${S}/cypress/cyfmac43430-sdio.clm_blob $d/brcmfmac43430-sdio.clm_blob
	install -m 0644 ${S}/brcm/brcmfmac43430-sdio.AP6212.txt $d/
}
