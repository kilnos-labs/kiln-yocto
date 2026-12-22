SUMMARY = "Kiln OS recovery for the Flashforge Creator 5 / 5 Pro (creator5_recovery_defconfig)"
DESCRIPTION = "Slot A's root filesystem: LZO squashfs and tar, plus rootfs.id and \
rootfs.hwrevision (creator5 1.0), in the deploy folder creator5-recovery/ as Buildroot's \
board/flashforge-x2600-recovery/post-image.sh leaves them. Built in multiconfig \
creator5-recovery; kiln-image-creator5 carries it."
LICENSE = "MIT"
inherit image kiln-skel

# creator5_recovery_defconfig = ad5x_recovery_defconfig with
# board/creator5-recovery/defconfig.fragment: kiln-image-ad5x-recovery's
# packages (meta-ad5x) with the Creator 5's 6.6 (BR2_PACKAGE_AD5X_KERNEL66:
# S00ad5x-recovery-kernel chainloads it from p1's stock 5.10), the RTL815x
# firmware (BR2_PACKAGE_LINUX_FIRMWARE_RTL_815X) and no Kiln boot loader
# (BR2_PACKAGE_AD5X_BOOTLOADER off)
IMAGE_INSTALL = " \
	os-release netbase base-files buildroot-skeleton-users busybox busybox-udhcpc busybox-syslog eudev \
	buildroot-initscripts buildroot-initscripts-crond buildroot-initscripts-dropbear \
	buildroot-initscripts-skel \
	dropbear iw wpa-supplicant wpa-supplicant-cli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs dosfstools squashfs-tools \
	swupdate swupdate-client swupdate-ipc swupdate-progress swupdate-tools-ipc swupdate-www \
	libubootenv-bin libgcc \
	kiln-recovery flashforge-x2600-recovery kiln-recovery-ui \
	ad5x-kernel66 kiln-firmware-rtl815x \
"
# As the AD5X's recovery: not in Buildroot's recovery (wpa_passphrase,
# wpa_supplicant's empty plugin package); libgcc_s for glibc's
# pthread_cancel/backtrace; BusyBox's flock
BAD_RECOMMENDATIONS += "wpa-supplicant-passphrase wpa-supplicant-plugins"
ROOTFS_RO_UNNEEDED:append = " util-linux-flock"
IMAGE_FEATURES = "read-only-rootfs empty-root-password allow-root-login"
IMAGE_LINGUAS = ""
# BR2_TARGET_ROOTFS_SQUASHFS4_LZO and _TAR only (no ext4: the main image's)
IMAGE_FSTYPES = "squashfs-lzo tar"
KILN_VERSION ??= "v1.3.0-yocto-trial"
COMPATIBLE_MACHINE = "creator5"
# Buildroot's skeleton inittab with the ttyS0 getty, by path; Buildroot's
# skeleton users (meta-ad5x's buildroot-skeleton-users, found in BBPATH)
KILN_C5_INITTAB := "${THISDIR}/files/inittab"
KILN_C5_SKEL_USERS := "${@os.path.dirname(bb.utils.which(d.getVar('BBPATH'), 'recipes-core/buildroot-skeleton-users/files/passwd') or '/nonexistent/passwd')}"
# (a comparison only: the files come from the package buildroot-skeleton-users)
KILN_C5_SKEL_USERS[vardepvalue] = "buildroot-skeleton-users"
# The path is this checkout's; the content is in do_rootfs's file-checksums
KILN_C5_INITTAB[vardepvalue] = "inittab"
do_rootfs[file-checksums] += "${KILN_C5_INITTAB}:True"

KILN_REC = "${KILN_SRC}/buildroot/board"
do_rootfs[file-checksums] += "${KILN_REC}/common/recovery:True ${KILN_REC}/creator5-recovery:True \
	${KILN_REC}/flashforge-x2600-recovery:True ${KILN_REC}/common/rootfs-overlay:True \
	${KILN_REC}/creator5/device.toml:True ${KILN_SRC}/kernel-ingenic66:True ${KILN_SRC}/buildroot/PINS:True"
KILN_SKEL_FSTAB = "1"
ROOTFS_POSTPROCESS_COMMAND += "kiln_skel kiln_recovery_rootfs"
IMAGE_PREPROCESS_COMMAND += "kiln_passwd"
kiln_passwd() {
	if [ -f ${IMAGE_ROOTFS}/usr/lib/kiln/passwd ]; then
		rm -f ${IMAGE_ROOTFS}/usr/bin/passwd
		cp ${IMAGE_ROOTFS}/usr/lib/kiln/passwd ${IMAGE_ROOTFS}/usr/bin/passwd
	fi
}
do_rootfs[depends] += "python3-native:do_populate_sysroot openssl-native:do_populate_sysroot"
kiln_recovery_rootfs() {
	R=${IMAGE_ROOTFS}
	cmp -s $R/etc/passwd ${KILN_C5_SKEL_USERS}/passwd ||
		bbfatal "recovery /etc/passwd is not Buildroot's (base-passwd installed?)"
	# Buildroot's system settings and skeleton (BR2_TARGET_GENERIC_HOSTNAME
	# "creator5-recovery")
	echo creator5-recovery > $R/etc/hostname
	echo "Kiln OS recovery" > $R/etc/issue
	install -m 0644 ${KILN_C5_INITTAB} $R/etc/inittab
	mkdir -p $R/etc/cron/crontabs $R${datadir}/udhcpc/default.script.d
	rm -rf $R/etc/dropbear && ln -s /var/run/dropbear $R/etc/dropbear
	[ -e $R/etc/resolv.conf ] || ln -sf ../run/resolv.conf $R/etc/resolv.conf
	[ -e $R/etc/mtab ] || ln -sf ../proc/self/mounts $R/etc/mtab
	ln -sf bin/busybox $R/linuxrc
	rm -rf $R/etc/rc?.d $R/etc/localtime $R/etc/timezone
	# No urandom-scripts in the recovery (BR2_PACKAGE_URANDOM_SCRIPTS off)
	rm -f $R/etc/init.d/S01seedrng
	# BR2_ROOTFS_OVERLAY (Kiln's recovery overlay, then the Creator 5's),
	# then BR2_ROOTFS_POST_BUILD_SCRIPT (Kiln's recovery post-build, then
	# the Creator 5's: no S06ad5x-modules, the AD5X-only tools refused, the
	# SPL table's shorter userdata, VERSION_CODENAME, the 6.6's source ID,
	# the content ID without xImage and chainload.ko), unchanged
	for o in ${KILN_REC}/common/recovery/rootfs-overlay ${KILN_REC}/creator5-recovery/rootfs-overlay; do
		cp -R --no-preserve=ownership $o/. $R/
	done
	shim=${WORKDIR}/kiln-br-shim
	rm -rf $shim && mkdir -p $shim/host/bin $shim/home
	ln -s ${STAGING_BINDIR_NATIVE}/python3-native/python3 $shim/host/bin/python3
	printf 'BR2_KILN_PRINTER="%s"\nBR2_PACKAGE_FLASHFORGE_X2600_RECOVERY=y\nBR2_PACKAGE_AD5X_KERNEL66=y\n' "${KILN_PRINTER}" > $shim/config
	# HOME: an empty folder, so no key of the build user's can be read (an
	# unsigned build; signing happens outside the build)
	for s in ${KILN_REC}/common/recovery/post-build.sh ${KILN_REC}/creator5-recovery/post-build.sh; do
		bbnote "kiln: running $s"
		env -u AD5X_SWU_SIGNED -u AD5X_SWU_PUBKEY -u AD5X_SWU_KEY \
			HOME=$shim/home BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot BR2_CONFIG=$shim/config \
			HOST_DIR=$shim/host TARGET_DIR=$R AD5X_VERSION=${KILN_VERSION} AD5X_VENDOR_FREE=1 \
			sh -e $s $R
	done
}

# The content ID again, over the tree as it goes into the image (as
# kiln-image-ad5x-recovery's kiln_recovery_id: OE changes the tree after the
# post-build), with the Creator 5 post-build's exceptions: xImage and
# chainload.ko (their source ID, /usr/lib/ad5x/kernel66/source-id, counts
# instead). The last preprocess command
IMAGE_PREPROCESS_COMMAND:append = " kiln_recovery_id"
kiln_recovery_id() {
	. ${KILN_REC}/common/recovery/content-id.sh
	recovery_content_id ${IMAGE_ROOTFS} ./usr/lib/ad5x/kernel66/xImage ./usr/lib/ad5x/kernel66/chainload.ko
}

# BR2_ROOTFS_POST_IMAGE_SCRIPT (board/flashforge-x2600-recovery/post-image.sh)
# unchanged, on a BINARIES_DIR holding Buildroot's names; the result is the
# deploy folder creator5-recovery/ (with xImage-6.6, the post-image's copy of
# the image's 6.6). Link names: do_image_complete can rerun without do_image
IMAGE_POSTPROCESS_COMMAND += "kiln_recovery_bundle"
kiln_recovery_bundle() {
	OUT=${IMGDEPLOYDIR}/creator5-recovery
	rm -rf $OUT && mkdir -p $OUT
	cp -L ${IMGDEPLOYDIR}/${IMAGE_LINK_NAME}.squashfs-lzo $OUT/rootfs.squashfs
	cp -L ${IMGDEPLOYDIR}/${IMAGE_LINK_NAME}.tar $OUT/rootfs.tar
	env BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot BINARIES_DIR=$OUT TARGET_DIR=${IMAGE_ROOTFS} \
		AD5X_VENDOR_FREE=1 sh -e ${KILN_REC}/flashforge-x2600-recovery/post-image.sh
	read -r board rev < $OUT/rootfs.hwrevision
	[ "$board" = creator5 ] || bbfatal "recovery rootfs.hwrevision is '$board $rev', not the Creator 5's"
}

# ad5x-release (KILN_VERSION) and the content id: a new Kiln commit, a new recovery
do_rootfs[vardeps] += "KILN_COMMIT KILN_DATE_EPOCH KILN_VERSION"
REPRODUCIBLE_TIMESTAMP_ROOTFS = "${KILN_DATE_EPOCH}"
