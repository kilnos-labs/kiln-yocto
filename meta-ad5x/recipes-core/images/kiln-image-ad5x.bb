SUMMARY = "Kiln OS system image for the Flashforge AD5X (ad5x_defconfig)"
DESCRIPTION = "The LZO squashfs for one 100 MiB A/B slot (checked on the compressed \
file: do_kiln_check_slot) and the same tree as a tar for Kiln's qemu-user tests. Carries \
the recovery OS of multiconfig ad5x-recovery (/usr/share/ad5x/recovery) as \
board/common/post-build.sh puts it there."
LICENSE = "MIT"
inherit kiln-image

# ad5x_defconfig's packages (platform/x2600 + board/common + board/ad5x),
# matched against Buildroot's target tree. Left out on purpose, as there:
# util-linux programs (only its libraries, as dependencies), dosfstools,
# curl (libcurl for git), tc and bridge, kmod (BusyBox's), linux-firmware
# (the Wi-Fi firmware is the stock system's, vendor-free), mdev (eudev)
IMAGE_INSTALL = " \
	${KILN_AD5X_KERNEL_PACKAGES} ${KILN_AD5X_RUST_PACKAGES} \
	busybox busybox-udhcpc busybox-syslog eudev \
	buildroot-initscripts buildroot-initscripts-chrony buildroot-initscripts-skel \
	buildroot-initscripts-dbus buildroot-initscripts-networkmanager \
	os-release netbase kiln-users kiln-system \
	flashforge-x2600 ad5x-system ad5x-memtest helixscreen \
	dropbear sudo ${KILN_IPROUTE2_TOOLS} iw wpa-supplicant wpa-supplicant-cli \
	wpa-supplicant-passphrase wireless-regdb-static \
	dbus networkmanager networkmanager-nmcli \
	e2fsprogs e2fsprogs-e2fsck e2fsprogs-mke2fs e2fsprogs-tune2fs squashfs-tools \
	ca-certificates tzdata chrony chronyc git nginx ustreamer \
	${KILN_PYTHON3_STDLIB} python3-numpy python3-can python3-pillow klipper moonraker \
	fluidd mainsail \
"
# Buildroot's iproute2 on the AD5X: ip, ss, genl, ifstat, lnstat (ctstat,
# rtstat), nstat, rtacct, routel, rtmon; no tc, no bridge
KILN_IPROUTE2_TOOLS = "iproute2 iproute2-ip iproute2-ss iproute2-genl iproute2-ifstat \
	iproute2-lnstat iproute2-nstat iproute2-rtacct iproute2-routel"
# The same standard library as the Neptune 4 Max's (both Buildroot images
# have the same python3 options; KILN_PYTHON3_DROP likewise)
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

# BR2_ROOTFS_OVERLAY of board/ad5x/defconfig.fragment; the post-build is
# board/common's only (no board/ad5x/post-build.sh)
KILN_OVERLAYS = "${KILN_SRC}/buildroot/board/common/rootfs-overlay \
	${KILN_SRC}/buildroot/board/flashforge-x2600/rootfs-overlay \
	${KILN_SRC}/buildroot/board/ad5x/rootfs-overlay"
KILN_POST_BUILD = "${KILN_SRC}/buildroot/board/common/post-build.sh"
do_rootfs[file-checksums] += "${KILN_SRC}/buildroot/board/flashforge-x2600:True"
# BR2_PACKAGE_FLASHFORGE_X2600: post-build.sh's bundle_stock step, which in
# a vendor-free build (AD5X_VENDOR_FREE=1, release.sh's public builds)
# writes vendor-mode "none" and bundles nothing
KILN_BR2_CONFIG = "BR2_PACKAGE_FLASHFORGE_X2600=y"
KILN_SKEL_FSTAB = "1"

# The recovery OS this image carries (post-build.sh: AD5X_RECOVERY_IMAGE,
# with rootfs.id and rootfs.hwrevision beside it), built first in
# multiconfig ad5x-recovery
do_rootfs[mcdepends] = "mc::ad5x-recovery:kiln-image-ad5x-recovery:do_image_complete"
KILN_AD5X_RECOVERY_DEPLOY = "${KILN_RECOVERY_TMPDIR}/deploy/images/${MACHINE}/ad5x-recovery"
KILN_POST_BUILD_ENV = "AD5X_RECOVERY_IMAGE=${WORKDIR}/kiln-recovery-shim/rootfs.squashfs AD5X_VENDOR_FREE=1"
ROOTFS_POSTPROCESS_COMMAND:prepend = "kiln_recovery_shim kiln_ad5x_system "
kiln_recovery_shim() {
	rm -rf ${WORKDIR}/kiln-recovery-shim
	cp -R ${KILN_AD5X_RECOVERY_DEPLOY} ${WORKDIR}/kiln-recovery-shim
}
# Buildroot's system settings (BR2_TARGET_GENERIC_*), before the overlays
kiln_ad5x_system() {
	R=${IMAGE_ROOTFS}
	echo ad5x > $R/etc/hostname
	echo "Kiln OS" > $R/etc/issue
	install -m 0644 ${KILN_AD5X_INITTAB} $R/etc/inittab
	ln -sf bin/busybox $R/linuxrc
	# BR2_TARGET_LOCALTIME="Etc/UTC"
	ln -sf ../usr/share/zoneinfo/Etc/UTC $R/etc/localtime
	echo Etc/UTC > $R/etc/timezone
	kiln_zoneinfo_layout $R${datadir}/zoneinfo
	# Buildroot's python3 package installs /usr/bin/python -> python3;
	# plugins with "#!/usr/bin/env python" run on Buildroot images
	[ -e $R${bindir}/python ] || ln -s python3 $R${bindir}/python
}
# Buildroot's tzdata layout (package/tzdata): every zone once in posix/ and
# right/, the top-level names links to posix/NAME; no tzdata.zi or
# leapseconds (zic's inputs). OE's tzdata (allarch, shared by every
# machine) installs the top level as copies, so the layout is set here, for
# this image only. The zones are the same set; OE's are zic's slim format
# (Buildroot's fat), which glibc and Python's zoneinfo read alike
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
KILN_AD5X_INITTAB := "${THISDIR}/files/inittab"
# The path is this checkout's; the content is in do_rootfs's file-checksums
KILN_AD5X_INITTAB[vardepvalue] = "inittab"
do_rootfs[file-checksums] += "${KILN_AD5X_INITTAB}:True"
# util-linux's flock came only for run-postinsts, which a read-only root
# drops: BusyBox's flock (CONFIG_FLOCK), as Buildroot's image
ROOTFS_RO_UNNEEDED:append = " util-linux-flock"
COMPATIBLE_MACHINE = "ad5x"
