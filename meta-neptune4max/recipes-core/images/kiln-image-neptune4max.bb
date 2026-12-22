SUMMARY = "Kiln OS main image for the Elegoo Neptune 4 Max (trial)"
LICENSE = "MIT"
inherit kiln-image

# neptune4max_defconfig's packages (TRIAL.md, parity table)
IMAGE_INSTALL = " \
	kernel-image kernel-devicetree \
	busybox busybox-udhcpc busybox-syslog eudev kmod \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system neptune4max-system neptune4max-mcu-firmware \
	dropbear sudo iproute2 ${KILN_IPROUTE2_TOOLS} iw wpa-supplicant wpa-supplicant-cli wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-resize2fs e2fsprogs-mke2fs e2fsprogs-tune2fs \
	dosfstools ${KILN_UTIL_LINUX} \
	ca-certificates tzdata chrony chronyc git curl nginx ustreamer rt-tests numactl stm32flash \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-aiodns python3-brotli klipper moonraker \
	fluidd mainsail display-connector \
	linux-firmware-bcm43430 linux-firmware-cypress-license \
"

# Buildroot's iproute2 installs all its tools
KILN_IPROUTE2_TOOLS = "iproute2-tc iproute2-bridge iproute2-ss iproute2-genl iproute2-ifstat \
	iproute2-lnstat iproute2-nstat iproute2-rtacct iproute2-routel"
# The util-linux programs Buildroot's image has (BR2_PACKAGE_UTIL_LINUX_*
# in neptune4max_defconfig, matched program by program; lastlog2 has no
# OE package of its own and is left out)
KILN_UTIL_LINUX = "util-linux-addpart util-linux-bits util-linux-blkdiscard util-linux-blkid \
	util-linux-blkpr util-linux-blkzone util-linux-blockdev util-linux-cfdisk util-linux-chcpu \
	util-linux-choom util-linux-chrt util-linux-col util-linux-colcrt util-linux-colrm \
	util-linux-column util-linux-coresched util-linux-ctrlaltdel util-linux-delpart \
	util-linux-dmesg util-linux-enosys util-linux-exch util-linux-fadvise util-linux-fdisk \
	util-linux-fincore util-linux-findfs util-linux-findmnt util-linux-flock util-linux-fsfreeze \
	util-linux-fstrim util-linux-getopt util-linux-hexdump util-linux-ionice util-linux-isosize \
	util-linux-ldattach util-linux-look util-linux-lsblk util-linux-lsclocks util-linux-lscpu \
	util-linux-lsipc util-linux-lsirq util-linux-lslocks util-linux-lsns util-linux-mcookie \
	util-linux-mkfs util-linux-mkswap util-linux-namei util-linux-partx util-linux-pipesz \
	util-linux-prlimit util-linux-readprofile util-linux-renice util-linux-resizepart \
	util-linux-rev util-linux-rtcwake util-linux-script util-linux-scriptlive \
	util-linux-scriptreplay util-linux-setarch util-linux-setpgid util-linux-setsid \
	util-linux-sfdisk util-linux-swaplabel util-linux-swapoff util-linux-swapon \
	util-linux-taskset util-linux-uclampset util-linux-uuidgen util-linux-uuidparse \
	util-linux-whereis"
# The standard library Buildroot's python3 installs (its file list matched
# module by module: no tkinter, idle, tests, pydoc data, 2to3)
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

# Buildroot's python3 for this printer is built without bz2, lzma, zstd,
# the CJK codecs, decimal, uuid and pydoc's data (no BR2_PACKAGE_PYTHON3_*
# for them); OE always builds them into its core packages
KILN_PYTHON3_DROP = "lib-dynload/_bz2.* lib-dynload/_lzma.* lib-dynload/_zstd.* \
	lib-dynload/_codecs_cn.* lib-dynload/_codecs_hk.* lib-dynload/_codecs_iso2022.* \
	lib-dynload/_codecs_jp.* lib-dynload/_codecs_kr.* lib-dynload/_codecs_tw.* \
	lib-dynload/_decimal.* lib-dynload/_uuid.* pydoc_data"

# The recovery this image carries (board/neptune4max/post-build.sh,
# N4M_RECOVERY): built first, in multiconfig neptune4max-recovery
do_rootfs[mcdepends] = "mc::${MACHINE}-recovery:kiln-image-neptune4max-recovery:do_image_complete"
KILN_POST_BUILD_ENV = "N4M_RECOVERY=${WORKDIR}/kiln-recovery-shim"
ROOTFS_POSTPROCESS_COMMAND:prepend = "kiln_recovery_shim "
kiln_recovery_shim() {
	rm -rf ${WORKDIR}/kiln-recovery-shim && mkdir -p ${WORKDIR}/kiln-recovery-shim/images
	cp -R ${KILN_RECOVERY_TMPDIR}/deploy/images/${MACHINE}/neptune-recovery \
		${WORKDIR}/kiln-recovery-shim/images/neptune-recovery
}

# The boot loader and mainboard firmware that go on the same eMMC image
# (kiln-neptune4max-emmc): their licences in this image's
# image_license.manifest (license_image lists deployed dependencies)
do_image_complete[depends] += "u-boot-kiln-neptune4max:do_deploy neptune4max-mcu-firmware:do_deploy"

# /boot as Buildroot's: the kernel a regular file named Image (and the dtb).
# U-Boot loads /boot/Image from the slot with sqfsload, which is not proven
# to follow a squashfs symlink, and KERNEL_IMAGETYPE_SYMLINK makes Image a
# link to Image-<version>: the link replaced by its file, last
ROOTFS_POSTPROCESS_COMMAND += "kiln_boot_image_file"
kiln_boot_image_file() {
	if [ -L ${IMAGE_ROOTFS}/boot/Image ]; then
		t=$(readlink ${IMAGE_ROOTFS}/boot/Image)
		case "$t" in
		*/*) bbfatal "kiln: /boot/Image links outside /boot ($t)" ;;
		esac
		rm ${IMAGE_ROOTFS}/boot/Image
		mv ${IMAGE_ROOTFS}/boot/$t ${IMAGE_ROOTFS}/boot/Image
	fi
	if [ -L ${IMAGE_ROOTFS}/boot/Image ] || [ ! -f ${IMAGE_ROOTFS}/boot/Image ]; then
		bbfatal "kiln: /boot/Image is not a regular file"
	fi
}

# The shared start scripts' AD5X-only paths, which this image doesn't ship
# (Kiln's per-printer layout) and calls only behind a check: the AD5X
# update zip, IFS, memory mode, kernel retry, recovery boot (requests the
# Neptune never makes), the AD5X U-Boot state (uboot.sh sourced only if
# present) and the slot flag functions (slot.sh sourced only if present)
KILN_SMOKE_OPTIONAL:append = " ad5x-boot-recovery ad5x-kernel ad5x-mcu ad5x-mcu-version \
	ad5x-memory ad5x-update uboot_started uboot_text uboot_val read_flag flag_for start_done"
