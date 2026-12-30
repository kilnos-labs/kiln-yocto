SUMMARY = "Kiln OS system image for the Snapmaker U1"
DESCRIPTION = "The zstd squashfs for one 300 MiB A/B slot (system_a, system_b); the kernel \
goes in the slot's boot partition (kiln-boot-snapmakeru1)."
LICENSE = "MIT"
inherit kiln-image

IMAGE_INSTALL = " \
	kernel-modules \
	busybox busybox-udhcpc busybox-syslog eudev kmod \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system snapmakeru1-system snapmakeru1-mcu-firmware helixscreen \
	dropbear sudo iproute2 iproute2-ss iproute2-tc iw wpa-supplicant wpa-supplicant-cli \
	wpa-supplicant-passphrase wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-resize2fs e2fsprogs-mke2fs e2fsprogs-tune2fs \
	dosfstools util-linux-blkid util-linux-lsblk util-linux-findmnt util-linux-flock \
	util-linux-taskset util-linux-chrt util-linux-setsid squashfs-tools \
	ca-certificates tzdata chrony chronyc git curl nginx ustreamer dfu-util \
	libgpiod libgpiod-tools \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-pillow \
	python3-aiodns python3-brotli klipper moonraker \
	fluidd mainsail \
	linux-firmware-bcm43430 linux-firmware-cypress-license \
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

# The boot partition's image, of the same build, in the root too: a Kiln OS
# update is this one file (u1-update)
do_rootfs[depends] += "kiln-boot-snapmakeru1:do_deploy"
ROOTFS_POSTPROCESS_COMMAND += "u1_kernel"
u1_kernel() {
	rm -f ${IMAGE_ROOTFS}/boot/Image	# the kernel package's link to nothing
	install -D -m 0644 ${DEPLOY_DIR_IMAGE}/kiln-boot-snapmakeru1.img ${IMAGE_ROOTFS}/boot/kiln-boot.img
}

# The shared start scripts' AD5X-only paths, which this image doesn't ship
# and calls only behind a check (as on the Neptune 4 Max)
KILN_SMOKE_OPTIONAL:append = " ad5x-boot-recovery ad5x-kernel ad5x-mcu ad5x-mcu-version \
	ad5x-memory ad5x-update uboot_started uboot_text uboot_val read_flag flag_for start_done"
