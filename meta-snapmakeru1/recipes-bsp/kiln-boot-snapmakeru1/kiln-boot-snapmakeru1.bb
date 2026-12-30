SUMMARY = "The Snapmaker U1's boot partition image: kernel, device tree, logo"
DESCRIPTION = "A FIT as Snapmaker's boot.img (board/snapmakeru1/boot-image): the \
printer's own U-Boot starts it from the slot's boot partition."
inherit kiln-src deploy python3native nopackages
SRC_URI = "file://buildroot/board/snapmakeru1/boot-image/"
P_ = "${S}/buildroot/board/snapmakeru1/boot-image"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "snapmakeru1"
INHIBIT_DEFAULT_DEPS = "1"
DEPENDS = "u-boot-tools-native dtc-native lz4-native"
B = "${WORKDIR}/build"
do_compile[cleandirs] = "${B}"
do_compile[depends] += "virtual/kernel:do_deploy"
# boot_a, boot_b
BOOT_MAX_BYTES = "33554432"

do_configure[noexec] = "1"
do_compile() {
	# KILN_U1_BOOT_EPOCH (machine conf), not the Kiln commit's date
	export SOURCE_DATE_EPOCH=${KILN_U1_BOOT_EPOCH}
	d=${DEPLOY_DIR_IMAGE}
	cp -L $d/rk3562-snapmaker-u1.dtb ${B}/u1.dtb
	# the frame Snapmaker's has: 4 MiB independent blocks, content checksum
	lz4 -9 -B7 -f -c $d/Image-initramfs-${MACHINE}.bin > ${B}/Image.lz4
	${PYTHON} ${P_}/kiln_bootimg.py resource ${B}/resource.img \
		rk-kernel.dtb=${B}/u1.dtb logo.bmp=${P_}/logo.bmp logo_kernel.bmp=${P_}/logo.bmp
	sed -e "s|@FDT@|${B}/u1.dtb|" -e "s|@KERNEL@|${B}/Image.lz4|" \
		-e "s|@RESOURCE@|${B}/resource.img|" ${P_}/boot-kiln.its.in > ${B}/boot.its
	mkimage -E -p 0x800 -B 0x200 -f ${B}/boot.its ${B}/boot.img
	${PYTHON} ${P_}/kiln_bootimg.py finalize ${B}/boot.img
	${PYTHON} ${P_}/kiln_bootimg.py verify ${B}/boot.img
	n=$(stat -c %s ${B}/boot.img)
	[ $n -le ${BOOT_MAX_BYTES} ] || bbfatal "boot.img: $n bytes, the partition holds ${BOOT_MAX_BYTES}"
}
do_install[noexec] = "1"
do_deploy() {
	install -m 0644 ${B}/boot.img ${DEPLOYDIR}/kiln-boot-snapmakeru1.img
}
addtask deploy after do_compile before do_build
