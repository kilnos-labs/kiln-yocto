SUMMARY = "Kiln OS system image for the Flashforge Adventurer 5M (ad5m_defconfig)"
DESCRIPTION = "The system as a tar, and the install and update files board/ad5m's \
make_package.py makes of it. No kernel: the printer's own starts it, from a folder on the \
data partition."
LICENSE = "MIT"
inherit kiln-image

# ad5m_defconfig's packages: kiln-image-ad5x's less its kernels, Kiln's Rust
# programs (no armv7 build), recovery OS and X2600 start-up, and
# squashfs-tools (its recovery's), plus the static kiln-start
IMAGE_INSTALL = " \
	busybox busybox-udhcpc busybox-syslog eudev \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system kiln-start helixscreen \
	dropbear sudo ${KILN_IPROUTE2_TOOLS} iw wpa-supplicant wpa-supplicant-cli \
	wpa-supplicant-passphrase wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs \
	ca-certificates tzdata chrony chronyc git nginx ustreamer \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-pillow klipper moonraker \
	fluidd mainsail \
"
# The AD5X's iproute2 tools, standard library and drops (the same options in
# both defconfigs)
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

# board/ad5m/post-build.sh: the static program is the package's (Kiln's
# script compiles it with Buildroot's compiler otherwise); the boards'
# firmware and its tools come from the Kiln tree, sums checked there
KILN_POST_BUILD_ENV = "KILN_START=${IMAGE_ROOTFS}/usr/lib/kiln/device/kiln-start"
do_rootfs[file-checksums] += "${KILN_SRC}/klipper/mcu-dicts/FLASHED_AD5M:True \
	${KILN_SRC}/klipper/mcu-firmware/ad5m:True ${KILN_SRC}/tools/boot_eboard.py:True \
	${KILN_SRC}/tools/flash_iap.py:True ${KILN_SRC}/tools/flash_n32.py:True \
	${KILN_SRC}/tools/mainboard_isp.py:True ${KILN_SRC}/tools/mcu_version.py:True"

# Buildroot's system settings (BR2_TARGET_GENERIC_*), before the overlays, as
# kiln-image-ad5x's
KILN_SKEL_FSTAB = "1"
ROOTFS_POSTPROCESS_COMMAND:prepend = "kiln_ad5m_system "
do_rootfs[file-checksums] += "${KILN_AD5M_DIR}/files/inittab:True"
kiln_ad5m_system() {
	R=${IMAGE_ROOTFS}
	echo ad5m > $R/etc/hostname
	echo "Kiln OS" > $R/etc/issue
	install -m 0644 ${KILN_AD5M_DIR}/files/inittab $R/etc/inittab
	ln -sf bin/busybox $R/linuxrc
	ln -sf ../usr/share/zoneinfo/Etc/UTC $R/etc/localtime
	echo Etc/UTC > $R/etc/timezone
	[ -e $R${bindir}/python ] || ln -s python3 $R${bindir}/python
	# Buildroot's tzdata layout: top-level names link to posix/NAME
	z=$R${datadir}/zoneinfo
	for p in $z/posix/*; do
		n=${p##*/}
		[ -e $z/$n ] || continue
		rm -rf $z/$n
		ln -s posix/$n $z/$n
	done
	rm -f $z/tzdata.zi $z/leapseconds
	# The certificates' links (../../..//usr/share/...) as absolute ones: three
	# of them are longer than the 100 characters a ustar header has for a link
	find $R${sysconfdir}/ssl/certs -type l | while read -r l; do
		t=$(readlink $l)
		case $t in ../../..//usr/*) ln -sfn /${t#../../..//} $l ;; esac
	done
}
# util-linux's flock came only for run-postinsts, which a read-only root
# drops: BusyBox's, as Buildroot's image
ROOTFS_RO_UNNEEDED:append = " util-linux-flock"

# The printer unpacks the tar with BusyBox's tar, Kiln's or Flashforge's.
# BusyBox skips pax headers, so a name only they hold would come out cut:
# ustar, where tar refuses such a name and the build stops. (:ad5m: the image
# types' class is read after this file)
IMAGE_CMD:tar:ad5m = "${IMAGE_CMD_TAR} --sort=name --format=ustar --numeric-owner -cf ${IMGDEPLOYDIR}/${IMAGE_NAME}.tar -C ${IMAGE_ROOTFS} ."

# The files for people and for the Update button (ad5m-out/ in the deploy
# folder), unpacked again as the printer does it
KILN_AD5M_BOARD = "${KILN_SRC}/buildroot/board/ad5m"
do_kiln_package[depends] += "qemu-native:do_populate_sysroot python3-native:do_populate_sysroot"
do_kiln_package[prefuncs] += "extend_recipe_sysroot"
do_kiln_package[file-checksums] += "${KILN_AD5M_BOARD}/installer:True ${KILN_AD5M_BOARD}/kiln-update:True \
	${KILN_AD5M_DIR}/files/check-package.py:True"
do_kiln_package[cleandirs] = "${IMGDEPLOYDIR}/ad5m-out ${WORKDIR}/kiln-package-check"
do_kiln_package() {
	out=${IMGDEPLOYDIR}/ad5m-out
	${STAGING_BINDIR_NATIVE}/python3-native/python3 ${KILN_AD5M_BOARD}/installer/make_package.py ${IMGDEPLOYDIR}/${IMAGE_LINK_NAME}.tar $out
	${STAGING_BINDIR_NATIVE}/python3-native/python3 ${KILN_AD5M_DIR}/files/check-package.py \
		$out/kiln-os-*-flashforge-ad5m-update.tar \
		${KILN_AD5M_BOARD}/kiln-update ${STAGING_BINDIR_NATIVE}/qemu-arm ${WORKDIR}/kiln-package-check
	rm -rf ${WORKDIR}/kiln-package-check
}
addtask kiln_package after do_image_tar before do_image_complete

# The shared start scripts' AD5X-only programs, called only behind a check
# (as on the Neptune 4 Max)
KILN_SMOKE_OPTIONAL:append = " ad5x-boot-recovery ad5x-kernel ad5x-mcu ad5x-mcu-version \
	ad5x-memory ad5x-update uboot_started uboot_text uboot_val read_flag flag_for start_done"

COMPATIBLE_MACHINE = "ad5m"
