SUMMARY = "Kiln OS system image for the Flashforge Creator 5 / 5 Pro (creator5_defconfig)"
DESCRIPTION = "The LZO squashfs for slot B (100 MiB, checked on the compressed file: \
do_kiln_check_slot), its ext4 copy (CREATOR5ROOT, 768 MiB) and the tree as a tar for \
Kiln's qemu-user tests. Carries the recovery OS of multiconfig creator5-recovery \
(/usr/share/ad5x/recovery), as board/common/post-build.sh puts it there with \
AD5X_RECOVERY_IMAGE."
LICENSE = "MIT"
inherit kiln-image

# creator5_defconfig = ad5x_defconfig with board/creator5/defconfig.fragment:
# kiln-image-ad5x's packages (the Buildroot-vs-Yocto file compare there) less what only the AD5X has (BR2_PACKAGE_AD5X_SYSTEM: its eboard,
# IFS and boards' firmware; BR2_PACKAGE_AD5X_KERNEL_MAINLINE: the 7.3 has
# no Creator 5 device tree), plus BR2_PACKAGE_LINUX_FIRMWARE_RTL_815X
# (kiln-firmware-rtl815x). Kiln's 6.6 is the Creator 5's (creator5.conf:
# BOARD=creator5, MCU=1). The Rust programs as on the AD5X (common.defconfig
# builds them for every X2600 printer; device.toml kiln_host = false only
# keeps klippy the default host)
IMAGE_INSTALL = " \
	ad5x-kernel66 kiln-host kiln-agent kiln-metadata \
	busybox busybox-udhcpc busybox-syslog eudev \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system \
	flashforge-x2600 ad5x-memtest helixscreen kiln-firmware-rtl815x \
	dropbear sudo ${KILN_IPROUTE2_TOOLS} iw wpa-supplicant wpa-supplicant-cli \
	wpa-supplicant-passphrase wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs squashfs-tools \
	ca-certificates tzdata chrony chronyc git nginx ustreamer \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-pillow klipper moonraker \
	fluidd mainsail \
"
# The AD5X's iproute2 tools, standard library and drops (same python3 and
# iproute2 options in both defconfigs)
KILN_IPROUTE2_TOOLS = "iproute2 iproute2-ip iproute2-ss iproute2-genl iproute2-ifstat \
	iproute2-lnstat iproute2-nstat iproute2-rtacct iproute2-routel"
KILN_PYTHON3_STDLIB = "python3-asyncio python3-audio python3-codecs python3-compile \
	python3-compression python3-core python3-crypt python3-ctypes python3-datetime python3-db \
	python3-debugger python3-difflib python3-doctest python3-email python3-ensurepip \
	python3-html python3-image python3-io python3-json python3-logging python3-mailbox \
	python3-math python3-mime python3-misc python3-mmap python3-multiprocessing \
	python3-netclient python3-netserver python3-numbers python3-pickle python3-plistlib \
	python3-pprint python3-profile python3-pydoc python3-resource python3-shell \
	python3-sqlite3 python3-statistics python3-stringold python3-syslog python3-terminal \
	python3-threading python3-tomllib python3-unittest python3-unixadmin python3-venv \
	python3-xml python3-xmlrpc python3-zoneinfo"
KILN_PYTHON3_DROP = "lib-dynload/_bz2.* lib-dynload/_lzma.* lib-dynload/_zstd.* \
	lib-dynload/_codecs_cn.* lib-dynload/_codecs_hk.* lib-dynload/_codecs_iso2022.* \
	lib-dynload/_codecs_jp.* lib-dynload/_codecs_kr.* lib-dynload/_codecs_tw.* \
	lib-dynload/_decimal.* lib-dynload/_uuid.* pydoc_data"

# BR2_ROOTFS_OVERLAY and BR2_ROOTFS_POST_BUILD_SCRIPT of creator5_defconfig:
# board/common's post-build, then board/creator5's (device profile, model
# detection, the main board's reset and flasher, the small boards' waker and
# flasher; kiln-image.bbclass's default KILN_POST_BUILD)
KILN_OVERLAYS = "${KILN_SRC}/buildroot/board/common/rootfs-overlay \
	${KILN_SRC}/buildroot/board/flashforge-x2600/rootfs-overlay \
	${KILN_SRC}/buildroot/board/creator5/rootfs-overlay"
do_rootfs[file-checksums] += "${KILN_SRC}/buildroot/board/flashforge-x2600:True \
	${KILN_SRC}/tools/flash_gd32.py:True ${KILN_SRC}/klipper/mcu-dicts:True"
# BR2_PACKAGE_FLASHFORGE_X2600: post-build.sh's bundle_stock step, which in
# a vendor-free build (AD5X_VENDOR_FREE=1) writes vendor-mode "none" and
# bundles nothing
KILN_BR2_CONFIG = "BR2_PACKAGE_FLASHFORGE_X2600=y"
KILN_SKEL_FSTAB = "1"

# The recovery OS this image carries (post-build.sh: AD5X_RECOVERY_IMAGE,
# with rootfs.id and rootfs.hwrevision "creator5 1.0" beside it; the
# post-build refuses another printer's), built first in multiconfig
# creator5-recovery
do_rootfs[mcdepends] = "mc::creator5-recovery:kiln-image-creator5-recovery:do_image_complete"
KILN_C5_RECOVERY_DEPLOY = "${KILN_RECOVERY_TMPDIR}/deploy/images/${MACHINE}/creator5-recovery"
KILN_POST_BUILD_ENV = "AD5X_RECOVERY_IMAGE=${WORKDIR}/kiln-recovery-shim/rootfs.squashfs AD5X_VENDOR_FREE=1 \
	PATH=${KILN_C5_PYTHON}:$PATH"
ROOTFS_POSTPROCESS_COMMAND:prepend = "kiln_recovery_shim kiln_c5_python kiln_creator5_system "
# The boards' update screens: board/creator5/post-build.sh runs
# tools/make_install_screens.py with the first python3 on PATH outside
# HOST_DIR, "the build machine's", with Pillow and Noto Sans. Here that is
# the native sysroot's python3, and make_logo.py gets the fonts' folder as in
# ad5x-system. A Kiln tree whose post-build.sh makes no screens never calls it
KILN_C5_PYTHON = "${WORKDIR}/kiln-c5-python"
do_rootfs[depends] += "python3-pillow-native:do_populate_sysroot kiln-fonts-noto-native:do_populate_sysroot"
do_rootfs[file-checksums] += "${KILN_SRC}/tools/mcu_version.py:True \
	${KILN_SRC}/tools/make_install_screens.py:True ${KILN_SRC}/tools/make_logo.py:True \
	${KILN_SRC}/klipper/mcu-firmware/creator5:${@os.path.isdir(d.getVar('KILN_SRC') + '/klipper/mcu-firmware/creator5')}"
kiln_c5_python() {
	rm -rf ${KILN_C5_PYTHON} && mkdir -p ${KILN_C5_PYTHON}
	cat > ${KILN_C5_PYTHON}/python3 <<EOC
#!/bin/sh
exec ${STAGING_BINDIR_NATIVE}/python3-native/python3 -I -B -c '
import os, runpy, sys
tools = os.path.dirname(os.path.abspath(sys.argv[1]))
sys.path.insert(0, tools)
import make_logo
make_logo.FONTS = "${STAGING_DATADIR_NATIVE}/kiln-fonts-noto"
del sys.argv[0]
runpy.run_path(sys.argv[0], run_name="__main__")' "\$@"
EOC
	chmod 0755 ${KILN_C5_PYTHON}/python3
}
kiln_recovery_shim() {
	rm -rf ${WORKDIR}/kiln-recovery-shim
	cp -R ${KILN_C5_RECOVERY_DEPLOY} ${WORKDIR}/kiln-recovery-shim
}
# Buildroot's system settings (BR2_TARGET_GENERIC_*: hostname creator5,
# issue, the ttyS0 getty), before the overlays; as kiln-image-ad5x's
kiln_creator5_system() {
	R=${IMAGE_ROOTFS}
	echo creator5 > $R/etc/hostname
	echo "Kiln OS" > $R/etc/issue
	install -m 0644 ${KILN_FFX2600_DIR}/files/inittab $R/etc/inittab
	ln -sf bin/busybox $R/linuxrc
	# BR2_TARGET_LOCALTIME="Etc/UTC"
	ln -sf ../usr/share/zoneinfo/Etc/UTC $R/etc/localtime
	echo Etc/UTC > $R/etc/timezone
	kiln_zoneinfo_layout $R${datadir}/zoneinfo
	# Buildroot's python3 installs /usr/bin/python -> python3
	[ -e $R${bindir}/python ] || ln -s python3 $R${bindir}/python
}
# Buildroot's tzdata layout (package/tzdata), as kiln-image-ad5x's: every
# zone once in posix/ and right/, the top-level names links to posix/NAME
kiln_zoneinfo_layout() {
	z=$1
	[ -d $z/posix ] || return 0
	for p in $z/posix/*; do
		n=${p##*/}
		[ -e $z/$n ] || continue
		rm -rf $z/$n
		ln -s posix/$n $z/$n
	done
	rm -f $z/tzdata.zi $z/leapseconds
}
# Buildroot's skeleton inittab with the ttyS0 getty (BR2_TARGET_GENERIC_GETTY),
# from Buildroot's own image (image recipes don't unpack: by path)
do_rootfs[file-checksums] += "${KILN_FFX2600_DIR}/files/inittab:True"
# util-linux's flock came only for run-postinsts, which a read-only root
# drops: BusyBox's flock (CONFIG_FLOCK), as Buildroot's image
ROOTFS_RO_UNNEEDED:append = " util-linux-flock"

# The shared start scripts' AD5X-only programs (package ad5x-system, not in
# creator5_defconfig), called only behind lib/printer.sh's printer check
# (docs/creator5/start-scripts.md): S61klipper's ad5x-mcu-version,
# S68ad5x-update-agent's ad5x-mcu. The list is the smoke check's run on the
# rc6 AD5X tree without ad5x-system and with board/creator5's files
# (2026-12-17); nothing else missing
KILN_SMOKE_OPTIONAL:append = " ad5x-mcu ad5x-mcu-version"

COMPATIBLE_MACHINE = "creator5"
