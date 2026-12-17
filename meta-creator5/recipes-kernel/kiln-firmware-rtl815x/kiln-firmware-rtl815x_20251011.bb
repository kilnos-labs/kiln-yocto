SUMMARY = "Firmware patches for Realtek RTL8153/RTL8156 USB Ethernet adapters (r8152)"
DESCRIPTION = "Buildroot's BR2_PACKAGE_LINUX_FIRMWARE_RTL_815X (creator5_defconfig and \
creator5_recovery_defconfig): rtl_nic/rtl8153a-2, -3, -4, rtl8153b-2, rtl8153c-1, \
rtl8156a-2 and rtl8156b-2, which the Creator 5's r8152 driver loads when present. From \
linux-firmware 20251011, the version Kiln's Buildroot (2026.02.3) installs, file by file."
HOMEPAGE = "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git"
# WHENCE, "Driver: r8152": "Licence: Redistributable. See
# LICENCE.rtlwifi_firmware.txt for details." (Buildroot's
# LINUX_FIRMWARE_ALL_LICENSE_FILES for RTL_815X; OE's linux-firmware has the
# same licence under this name). The licence file as downloaded (its name
# carries the commit), relative to S (= UNPACKDIR) in both: license.bbclass
# and SPDX 3 (create_spdx) join NO_GENERIC_LICENSE onto S
LICENSE = "Firmware-rtlwifi_firmware"
KILN_FW_LICENCE = "LICENCE.rtlwifi_firmware-${KILN_FW_COMMIT}.txt"
NO_GENERIC_LICENSE[Firmware-rtlwifi_firmware] = "${KILN_FW_LICENCE}"
LIC_FILES_CHKSUM = "file://${KILN_FW_LICENCE};md5=00d06cfd3eddd5a2698948ead2ad54a5"

# A separate recipe, not a split of OE's linux-firmware: that recipe is
# allarch and shared by every machine (a per-machine package there would
# change its signature for the other printers), and its version (20260410)
# is not Buildroot's. The tag 20251011 is commit 49fafa18 (git ls-remote,
# 2026-12-17); every file pinned by its sha256
KILN_FW_COMMIT = "49fafa182b23577825976524a3aef8e1bc8878bf"
KILN_FW_URL = "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain"
KILN_FW_FILES = "rtl8153a-2 rtl8153a-3 rtl8153a-4 rtl8153b-2 rtl8153c-1 rtl8156a-2 rtl8156b-2"
SRC_URI = "${KILN_FW_URL}/LICENCE.rtlwifi_firmware.txt?id=${KILN_FW_COMMIT};downloadfilename=LICENCE.rtlwifi_firmware-${KILN_FW_COMMIT}.txt;name=licence;unpack=0 \
           ${@' '.join('%s/rtl_nic/%s.fw?id=%s;downloadfilename=%s-%s.fw;name=%s;unpack=0' % (d.getVar('KILN_FW_URL'), f, d.getVar('KILN_FW_COMMIT'), f, d.getVar('KILN_FW_COMMIT'), f) for f in d.getVar('KILN_FW_FILES').split())}"
SRC_URI[licence.sha256sum] = "a61351665b4f264f6c631364f85b907d8f8f41f8b369533ef4021765f9f3b62e"
SRC_URI[rtl8153a-2.sha256sum] = "7d4f422ec0e8141576c1b486fe6b7c6ce8ec9ea1f650815fd4058878c038366d"
SRC_URI[rtl8153a-3.sha256sum] = "c7099a1b0fc80e02ff7276aacbb08b5771e2f5c763fb76a7a8df3a89d58d8208"
SRC_URI[rtl8153a-4.sha256sum] = "99a05414fc0ae3b99a453d73b5cae90bfa6d371320f78011fc58cb03a33e2a09"
SRC_URI[rtl8153b-2.sha256sum] = "137c9c752e8648ecfcf3b74ffc7d675c098145c222e2969721e6257af31716bc"
SRC_URI[rtl8153c-1.sha256sum] = "bbe5f74bd2625b71c9a70e0588472ef670b5eeb65f83b1202cd25b3381720a3f"
SRC_URI[rtl8156a-2.sha256sum] = "7b50f4a307bde7b3f384935537c4d9705457fa42613eb0003ffbc4e19461a1e0"
SRC_URI[rtl8156b-2.sha256sum] = "5a3b21e27305876af8eac4b9bd11a821487b338e4ac1b58b8be8d23467d3f91f"

S = "${UNPACKDIR}"
inherit allarch
INHIBIT_DEFAULT_DEPS = "1"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
	install -d ${D}${nonarch_base_libdir}/firmware/rtl_nic
	for f in ${KILN_FW_FILES}; do
		install -m 0644 ${UNPACKDIR}/$f-${KILN_FW_COMMIT}.fw ${D}${nonarch_base_libdir}/firmware/rtl_nic/$f.fw
	done
}
FILES:${PN} = "${nonarch_base_libdir}/firmware/rtl_nic"
# Firmware for the adapter, not code for the target CPU
INSANE_SKIP:${PN} = "arch"
