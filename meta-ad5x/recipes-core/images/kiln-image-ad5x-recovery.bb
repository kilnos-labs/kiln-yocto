SUMMARY = "Kiln OS recovery for the Flashforge AD5X (ad5x_recovery_defconfig)"
DESCRIPTION = "Slot A's root filesystem: LZO squashfs and tar, plus rootfs.id and \
rootfs.hwrevision, in the deploy folder ad5x-recovery/ as Buildroot's \
board/flashforge-x2600-recovery/post-image.sh leaves them. Built in multiconfig \
ad5x-recovery; kiln-image-ad5x carries it."
LICENSE = "MIT"
inherit image kiln-skel

# ad5x_recovery_defconfig's packages (platform/x2600 + board/ad5x-recovery),
# matched against Buildroot's recovery tree file by file: no Python, no
# seedrng, no zoneinfo, no Kiln 6.6, no OpenSSL, no D-Bus (wpa_supplicant
# and libkmod as Buildroot builds them: conf/multiconfig/ad5x-recovery.conf),
# fw_printenv/fw_setenv as Buildroot's libubootenv installs them
IMAGE_INSTALL = " \
	os-release netbase base-files buildroot-skeleton-users busybox busybox-udhcpc busybox-syslog eudev \
	buildroot-initscripts buildroot-initscripts-crond buildroot-initscripts-dropbear \
	buildroot-initscripts-skel \
	dropbear iw wpa-supplicant wpa-supplicant-cli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs dosfstools squashfs-tools \
	swupdate swupdate-client swupdate-ipc swupdate-progress swupdate-tools-ipc swupdate-www \
	libubootenv-bin libgcc \
	kiln-recovery flashforge-x2600-recovery kiln-recovery-ui ${KILN_AD5X_RECOVERY_BOOTLOADER} \
"
# Not in Buildroot's recovery: wpa_passphrase, wpa_supplicant's (empty)
# plugin package
BAD_RECOMMENDATIONS += "wpa-supplicant-passphrase wpa-supplicant-plugins"
# libgcc_s, as Buildroot's recovery has it: glibc loads it at run time for
# pthread_cancel/pthread_exit (swupdate, libswupdate, mksquashfs) and
# backtrace (e2fsck); no NEEDED entry pulls it in.
# util-linux's flock came only for run-postinsts, which a read-only root
# drops: BusyBox's flock (CONFIG_FLOCK) is Buildroot's
ROOTFS_RO_UNNEEDED:append = " util-linux-flock"
IMAGE_FEATURES = "read-only-rootfs empty-root-password allow-root-login"
IMAGE_LINGUAS = ""
KILN_VERSION ??= "v1.3.0-yocto-trial"
COMPATIBLE_MACHINE = "ad5x"
# Buildroot's skeleton inittab with the ttyS0 getty (BR2_TARGET_GENERIC_GETTY),
# from Buildroot's own image (image recipes don't unpack: by path)
KILN_AD5X_INITTAB := "${THISDIR}/files/inittab"
KILN_AD5X_SKEL_USERS := "${THISDIR}/../buildroot-skeleton-users/files"
# (a comparison only: the files come from the package buildroot-skeleton-users)
KILN_AD5X_SKEL_USERS[vardepvalue] = "buildroot-skeleton-users"
# The path is this checkout's; the content is in do_rootfs's file-checksums
KILN_AD5X_INITTAB[vardepvalue] = "inittab"
do_rootfs[file-checksums] += "${KILN_AD5X_INITTAB}:True"

KILN_REC = "${KILN_SRC}/buildroot/board"
do_rootfs[file-checksums] += "${KILN_REC}/common/recovery:True ${KILN_REC}/ad5x-recovery:True \
	${KILN_REC}/flashforge-x2600-recovery:True ${KILN_REC}/common/rootfs-overlay:True"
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
	# Buildroot's skeleton users (buildroot-skeleton-users), not base-passwd's
	# Debian list: one of base-passwd's or shadow's would show up here
	cmp -s $R/etc/passwd ${@d.getVar('KILN_AD5X_SKEL_USERS')}/passwd ||
		bbfatal "recovery /etc/passwd is not Buildroot's (base-passwd installed?)"
	# Buildroot's system settings and skeleton
	echo ad5x-recovery > $R/etc/hostname
	echo "Kiln OS recovery" > $R/etc/issue
	install -m 0644 ${KILN_AD5X_INITTAB} $R/etc/inittab
	mkdir -p $R/etc/cron/crontabs $R${datadir}/udhcpc/default.script.d
	rm -rf $R/etc/dropbear && ln -s /var/run/dropbear $R/etc/dropbear
	[ -e $R/etc/resolv.conf ] || ln -sf ../run/resolv.conf $R/etc/resolv.conf
	[ -e $R/etc/mtab ] || ln -sf ../proc/self/mounts $R/etc/mtab
	ln -sf bin/busybox $R/linuxrc
	rm -rf $R/etc/rc?.d $R/etc/localtime $R/etc/timezone
	# No urandom-scripts in the recovery (BR2_PACKAGE_URANDOM_SCRIPTS off)
	rm -f $R/etc/init.d/S01seedrng
	# BR2_ROOTFS_OVERLAY, then BR2_ROOTFS_POST_BUILD_SCRIPT, unchanged
	for o in ${KILN_REC}/common/recovery/rootfs-overlay ${KILN_REC}/ad5x-recovery/rootfs-overlay; do
		cp -R --no-preserve=ownership $o/. $R/
	done
	shim=${WORKDIR}/kiln-br-shim
	rm -rf $shim && mkdir -p $shim/host/bin $shim/home
	ln -s ${STAGING_BINDIR_NATIVE}/python3-native/python3 $shim/host/bin/python3
	printf 'BR2_KILN_PRINTER="%s"\nBR2_PACKAGE_FLASHFORGE_X2600_RECOVERY=y\n' "${KILN_PRINTER}" > $shim/config
	# HOME: an empty folder, so no key of the build user's can be read (an
	# unsigned build; signing happens outside the build)
	env -u AD5X_SWU_SIGNED -u AD5X_SWU_PUBKEY -u AD5X_SWU_KEY \
		HOME=$shim/home BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot BR2_CONFIG=$shim/config \
		HOST_DIR=$shim/host TARGET_DIR=$R AD5X_VERSION=${KILN_VERSION} AD5X_VENDOR_FREE=1 \
		sh -e ${KILN_REC}/common/recovery/post-build.sh $R
}

# The content ID again, over the tree as it goes into the image. Kiln's
# post-build computes it in ROOTFS_POSTPROCESS_COMMAND, where Buildroot's
# tree is final; in OE the rootfs changes after that: rootfs_reproducible
# rewrites /etc/version (made last among the postprocess commands),
# ROOTFS_RO_UNNEEDED packages are removed, the package manager's data (with
# per-build install times) is deleted, ldconfig runs, then kiln_passwd. Same
# method and file: Kiln's content-id.sh, unchanged, as the last preprocess
# command (after it only reproducible_final_image_task, which sets mtimes;
# the ID reads none). post-image.sh copies it to rootfs.id afterwards
IMAGE_PREPROCESS_COMMAND:append = " kiln_recovery_id"
kiln_recovery_id() {
	. ${KILN_REC}/common/recovery/content-id.sh
	recovery_content_id ${IMAGE_ROOTFS}
}

# BR2_ROOTFS_POST_IMAGE_SCRIPT (board/flashforge-x2600-recovery/post-image.sh)
# unchanged, on a BINARIES_DIR holding Buildroot's names; the result is the
# deploy folder ad5x-recovery/ (with the boot loader's dist, for the rescue kit)
IMAGE_POSTPROCESS_COMMAND += "kiln_recovery_bundle"
# The link names (IMAGE_LINK_NAME): do_image_complete can rerun without
# do_image (a task between them changed, kiln-rootfs-smoke), and then
# IMAGE_NAME's time stamp is not the one do_image wrote
kiln_recovery_bundle() {
	OUT=${IMGDEPLOYDIR}/ad5x-recovery
	rm -rf $OUT && mkdir -p $OUT
	cp -L ${IMGDEPLOYDIR}/${IMAGE_LINK_NAME}.squashfs-lzo $OUT/rootfs.squashfs
	cp -L ${IMGDEPLOYDIR}/${IMAGE_LINK_NAME}.tar $OUT/rootfs.tar
	env BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot BINARIES_DIR=$OUT TARGET_DIR=${IMAGE_ROOTFS} \
		AD5X_VENDOR_FREE=1 sh -e ${KILN_REC}/flashforge-x2600-recovery/post-image.sh
	if [ -n "${KILN_AD5X_RECOVERY_BOOTLOADER}" ] && [ -d ${DEPLOY_DIR_IMAGE}/${KILN_AD5X_BOOTLOADER_DEPLOY} ]; then
		cp -R ${DEPLOY_DIR_IMAGE}/${KILN_AD5X_BOOTLOADER_DEPLOY} $OUT/bootloader
	fi
}
do_image_complete[depends] += "${@'${KILN_AD5X_RECOVERY_BOOTLOADER}:do_deploy' if d.getVar('KILN_AD5X_RECOVERY_BOOTLOADER') else ''}"

# ad5x-release (KILN_VERSION) and the content id: a new Kiln commit, a new recovery
do_rootfs[vardeps] += "KILN_COMMIT KILN_DATE_EPOCH KILN_VERSION"
REPRODUCIBLE_TIMESTAMP_ROOTFS = "${KILN_DATE_EPOCH}"
