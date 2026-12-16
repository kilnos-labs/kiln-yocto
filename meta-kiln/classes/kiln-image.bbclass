# Kiln OS images: Kiln's overlays and Kiln's own Buildroot post-build
# scripts (board/common/post-build.sh, board/<printer>/post-build.sh) run
# unchanged on the OE rootfs, so the image gets the same files, trims and
# generated files (device.json, os-release, kiln-version, compiled .pyc) as
# the Buildroot image.
inherit image kiln-skel

KILN_PRINTER ??= ""
KILN_OVERLAYS ??= "${KILN_SRC}/buildroot/board/common/rootfs-overlay ${KILN_SRC}/buildroot/board/${KILN_PRINTER}/rootfs-overlay"
KILN_POST_BUILD ??= "${KILN_SRC}/buildroot/board/common/post-build.sh ${KILN_SRC}/buildroot/board/${KILN_PRINTER}/post-build.sh"
KILN_VERSION ??= "v1.3.0-yocto-trial"
# Extra VAR=value words for the post-build scripts' environment
KILN_POST_BUILD_ENV ??= ""
# Extra lines of the BR2_CONFIG shim the post-build scripts grep (one
# BR2_X=y word each; the AD5X: BR2_PACKAGE_FLASHFORGE_X2600=y, which makes
# board/common/post-build.sh run bundle-stock.sh)
KILN_BR2_CONFIG ??= ""
# kiln-version's COMMIT (git in KILN_SRC): a new Kiln commit makes a new image
do_rootfs[vardeps] += "KILN_COMMIT KILN_DATE_EPOCH"
# Rootfs file times: the Kiln commit date (kiln.conf)
REPRODUCIBLE_TIMESTAMP_ROOTFS = "${KILN_DATE_EPOCH}"

IMAGE_FEATURES += "read-only-rootfs empty-root-password"
IMAGE_LINGUAS = ""
do_rootfs[depends] += "python3-native:do_populate_sysroot"
do_rootfs[file-checksums] += "${@' '.join(p + ':True' for p in (d.getVar('KILN_OVERLAYS') + ' ' + d.getVar('KILN_POST_BUILD')).split())} ${KILN_SRC}/buildroot/board/common:True ${KILN_SRC}/buildroot/board/${KILN_PRINTER}:True ${KILN_SRC}/buildroot/package/kiln-system/lib/rootpw.sh:True"

ROOTFS_POSTPROCESS_COMMAND += "kiln_skel kiln_overlay kiln_pyc_only kiln_post_build kiln_pyc_paths"

# Buildroot's BR2_PACKAGE_PYTHON3_PYC_ONLY (a target-finalize hook, before
# the post-build scripts): under /usr/lib/python3.x each module is its .pyc
# in the place of the .py, the .py removed. OE
# ships the .py with __pycache__/NAME.cpython-3x.pyc: that .pyc is moved to
# NAME.pyc (sourceless, which Python imports) and the .py removed.
# KILN_PYTHON3_DROP: stdlib parts the machine's Buildroot python3 doesn't
# build (its BR2_PACKAGE_PYTHON3_* options), removed after that
KILN_PYC_ONLY ??= "1"
KILN_PYTHON3_DROP ??= ""
# After OE removed the build-time-only packages of a read-only root (shadow's
# prerm resets /usr/bin/passwd through update-alternatives)
IMAGE_PREPROCESS_COMMAND += "kiln_passwd"

kiln_passwd() {
	# passwd runs ad5x-passwd (kiln-system): over BusyBox's link
	if [ -f ${IMAGE_ROOTFS}/usr/lib/kiln/passwd ]; then
		rm -f ${IMAGE_ROOTFS}/usr/bin/passwd
		cp ${IMAGE_ROOTFS}/usr/lib/kiln/passwd ${IMAGE_ROOTFS}/usr/bin/passwd
	fi
}


kiln_overlay() {
	for o in ${KILN_OVERLAYS}; do
		[ -d "$o" ] || continue
		cp -R --no-preserve=ownership "$o/." ${IMAGE_ROOTFS}/
	done
	# Buildroot's dropbear on a read-only root: host keys in /var/run/dropbear
	# (S50dropbear expects this link; dropbear -R makes the keys)
	rm -rf ${IMAGE_ROOTFS}/etc/dropbear
	ln -s /var/run/dropbear ${IMAGE_ROOTFS}/etc/dropbear
	# Buildroot's skeleton links (read-only /etc): udhcpc writes the resolver
	# through /etc/resolv.conf
	[ -e ${IMAGE_ROOTFS}/etc/resolv.conf ] || ln -sf ../run/resolv.conf ${IMAGE_ROOTFS}/etc/resolv.conf
	[ -e ${IMAGE_ROOTFS}/etc/mtab ] || ln -sf ../proc/self/mounts ${IMAGE_ROOTFS}/etc/mtab
	# The image has no sysvinit runlevels: Kiln's rcS starts /etc/init.d/S*
	rm -rf ${IMAGE_ROOTFS}/etc/rc?.d
}

kiln_post_build() {
	shim=${WORKDIR}/kiln-br-shim
	rm -rf $shim && mkdir -p $shim/host/bin $shim/build/linux-firmware-oe
	ln -s ${STAGING_BINDIR_NATIVE}/python3-native/python3 $shim/host/bin/python3
	printf 'BR2_KILN_PRINTER="%s"\n' "${KILN_PRINTER}" > $shim/config
	for l in ${KILN_BR2_CONFIG}; do echo "$l" >> $shim/config; done
	lic=$(find ${IMAGE_ROOTFS}${nonarch_base_libdir}/firmware -name LICENCE.cypress | head -n1)
	[ -n "$lic" ] && cp $lic $shim/build/linux-firmware-oe/LICENCE.cypress
	for s in ${KILN_POST_BUILD}; do
		[ -f "$s" ] || continue
		bbnote "kiln: running $s"
		env BR2_EXTERNAL_AD5X_PATH=${KILN_SRC}/buildroot BR2_CONFIG=$shim/config \
			HOST_DIR=$shim/host BUILD_DIR=$shim/build TARGET_DIR=${IMAGE_ROOTFS} \
			AD5X_VERSION=${KILN_VERSION} KILN_DATE_EPOCH=${KILN_DATE_EPOCH} ${KILN_POST_BUILD_ENV} \
			sh -e "$s" ${IMAGE_ROOTFS}
	done
}

# Kiln's board/common/post-build.sh compiles Klipper and Moonraker with
# compileall and no -s/-p, so every code object's co_filename is the build
# path (${IMAGE_ROOTFS}/usr/lib/...; on Buildroot /work/repo/buildroot/
# output/target/...): a host path in the image, and the .pyc change with
# TMPDIR (the 276 .pyc of the reproducibility check, Klipper 201, Moonraker
# 75: the only files with a build path in the image). Compiled again here
# with the path the files have on the printer; same options otherwise.
# A no-op once Kiln's post-build passes -s/-p itself
kiln_pyc_paths() {
	for d in usr/lib/klipper usr/lib/moonraker; do
		[ -d ${IMAGE_ROOTFS}/$d ] || continue
		grep -rlaqF "${IMAGE_ROOTFS}/$d" ${IMAGE_ROOTFS}/$d --include='*.pyc' || continue
		${STAGING_BINDIR_NATIVE}/python3-native/python3 -m compileall -q -f -j 0 \
			--invalidation-mode unchecked-hash -s ${IMAGE_ROOTFS} -p / \
			${IMAGE_ROOTFS}/$d > /dev/null
		! grep -rlaqF "${IMAGE_ROOTFS}" ${IMAGE_ROOTFS}/$d --include='*.pyc' ||
			bbfatal "kiln: build path still in $d's .pyc"
	done
}

kiln_pyc_only() {
	[ "${KILN_PYC_ONLY}" = 1 ] || return 0
	for d in ${IMAGE_ROOTFS}${libdir}/python3.*; do
		[ -d "$d" ] || continue
		find "$d" -path '*/__pycache__/*.opt-*.pyc' -delete
		find "$d" -path '*/__pycache__/*.pyc' | while read -r c; do
			dir=${c%/__pycache__/*}
			base=${c##*/}
			base=${base%.cpython-*.pyc}
			if [ -f "$dir/$base.py" ]; then
				mv "$c" "$dir/$base.pyc"
				rm -f "$dir/$base.py"
			fi
		done
		find "$d" -depth -type d -name __pycache__ -empty -delete
		for p in ${KILN_PYTHON3_DROP}; do
			rm -rf "$d"/$p
		done
	done
}

# The compressed system image must fit one A/B slot (images-and-size.md):
# IMAGE_ROOTFS_MAXSIZE checks the unpacked size, not the .squashfs. The
# machine sets KILN_SLOT_MAX_BYTES (100 MiB on the X2600 printers, 512 MiB
# on the Neptune 4 Max); empty: no check
KILN_SLOT_MAX_BYTES ??= ""
KILN_SLOT_FSTYPE ??= "squashfs-zst"
python do_kiln_check_slot() {
    import os
    limit = d.getVar('KILN_SLOT_MAX_BYTES')
    if not limit:
        return
    f = os.path.join(d.getVar('IMGDEPLOYDIR'), d.getVar('IMAGE_NAME') + '.' + d.getVar('KILN_SLOT_FSTYPE'))
    if not os.path.exists(f):
        bb.fatal("kiln: no %s to check against the slot" % f)
    n = os.path.getsize(f)
    if n > int(limit):
        bb.fatal("kiln: system image %d bytes, a slot holds %s" % (n, limit))
    bb.note("kiln: system image %d bytes of %s (slot)" % (n, limit))
}
# After the image task of KILN_SLOT_FSTYPE (do_image_squashfs_zst,
# do_image_squashfs_lzo, ...), only when the machine sets a slot size
python () {
    fstype = d.getVar('KILN_SLOT_FSTYPE')
    if d.getVar('KILN_SLOT_MAX_BYTES') and fstype:
        bb.build.addtask('do_kiln_check_slot', 'do_image_complete',
                         'do_image_' + fstype.replace('-', '_'), d)
}
