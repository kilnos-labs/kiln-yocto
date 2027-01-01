# Kiln OS's system image for an FLSUN printer: ext4 without a journal for one
# 1 GiB slot of the card (conf/machine/include/flsun.inc), and the same tree
# as a tar. The printer's recipe adds its kernel, its system package and its
# own packages (KILN_FLSUN_PACKAGES).
LICENSE = "MIT"
inherit kiln-image

KILN_FLSUN_PACKAGES ??= ""
# flsunt1_defconfig and flsunv400_defconfig: the packages both name. No
# kiln-host, kiln-metadata, kiln-agent (Kiln's Rust programs aren't built for
# armv7) and no recovery OS. xz: flsun-system's Config.in selects it (the
# updates and the eMMC install unpack with it)
IMAGE_INSTALL = " \
	busybox busybox-udhcpc busybox-syslog eudev kmod \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system flsun-system kiln-flsun-mcu helixscreen \
	dropbear sudo iproute2 iproute2-ip iproute2-ss iw wpa-supplicant wpa-supplicant-cli \
	wpa-supplicant-passphrase wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs dosfstools xz \
	ca-certificates tzdata chrony chronyc git nginx ustreamer \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-pillow klipper moonraker \
	fluidd mainsail \
	linux-firmware-bcm43430 linux-firmware-cypress-license bluez5 \
	${KILN_FLSUN_PACKAGES} \
"
# The same standard library as the other printers'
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
KILN_PYTHON3_DROP = "pydoc_data"
KILN_SKEL_FSTAB = "1"

# What the board's post-build.sh takes from Buildroot's host folder:
# mkimage, python3, and fakeroot, which is a plain call here (do_rootfs runs
# under pseudo, which takes the ownership and the device node)
do_rootfs[depends] += "u-boot-tools-native:do_populate_sysroot"
KILN_FLSUN_HOST = "${WORKDIR}/flsun-host"
KILN_POST_BUILD_ENV = "HOST_DIR=${KILN_FLSUN_HOST}"
ROOTFS_POSTPROCESS_COMMAND:prepend = "flsun_host flsun_system "
flsun_host() {
	h=${KILN_FLSUN_HOST}/bin
	rm -rf ${KILN_FLSUN_HOST} && mkdir -p $h
	ln -s ${STAGING_BINDIR_NATIVE}/python3-native/python3 $h/python3
	ln -s ${STAGING_BINDIR_NATIVE}/mkimage $h/mkimage
	printf '#!/bin/sh\nexec "$@"\n' > $h/fakeroot
	chmod 0755 $h/fakeroot
}
# Buildroot's system settings (BR2_TARGET_GENERIC_*), before the overlays
flsun_system() {
	R=${IMAGE_ROOTFS}
	echo ${KILN_PRINTER} > $R/etc/hostname
	echo "Kiln OS" > $R/etc/issue
	sed -e 's/@GETTY@/${KILN_FLSUN_CONSOLE}/g' ${KILN_FLSUN_DIR}/files/inittab > $R/etc/inittab
	chmod 0644 $R/etc/inittab
	ln -sf ../usr/share/zoneinfo/Etc/UTC $R/etc/localtime
	echo Etc/UTC > $R/etc/timezone
	# Buildroot's dosfstools is in /sbin, where S01kilnlog calls it
	ln -sf ..${sbindir}/fsck.fat $R/sbin/fsck.fat
	# Buildroot's python3 package installs /usr/bin/python -> python3;
	# plugins with "#!/usr/bin/env python" run on Buildroot images
	[ -e $R${bindir}/python ] || ln -s python3 $R${bindir}/python
}
do_rootfs[file-checksums] += "${KILN_FLSUN_DIR}/files/inittab:True"
# The board scripts read more of the Kiln tree than the image's class lists
do_rootfs[file-checksums] += "${KILN_SRC}/klipper/flsun:True ${KILN_SRC}/buildroot/package/${KILN_PRINTER}-system:True"

# The shared start scripts' AD5X-only paths, which this image doesn't ship
# and calls only behind a check (as on the Neptune 4 Max)
KILN_SMOKE_OPTIONAL:append = " ad5x-boot-recovery ad5x-kernel ad5x-mcu ad5x-mcu-version \
	ad5x-memory ad5x-update uboot_started uboot_text uboot_val read_flag flag_for start_done"
