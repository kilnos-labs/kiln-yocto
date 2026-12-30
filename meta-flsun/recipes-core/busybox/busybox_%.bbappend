# One BusyBox with every applet, as Buildroot's (OE splits off the setuid
# ones): the T1's RAM tool (board/flsunt1/post-build.sh) takes
# /bin/busybox alone
BUSYBOX_SPLIT_SUID:flsun = "0"
# Kiln's patches for one printer (buildroot/patches/<printer>/busybox), from
# the machine conf: so the package is the machine's, not the tune's
KILN_FLSUN_BUSYBOX_PATCH_DIRS ??= ""
def kiln_flsun_busybox_patches(d):
    import glob, os
    out = []
    for sub in (d.getVar('KILN_FLSUN_BUSYBOX_PATCH_DIRS') or '').split():
        out += sorted(glob.glob(os.path.join(d.getVar('KILN_SRC'), 'buildroot/patches', sub, 'busybox', '*.patch')))
    return ' '.join('file://' + p for p in out)
SRC_URI:append:flsun = " ${@kiln_flsun_busybox_patches(d)}"
ERROR_QA:remove:flsun = "patch-status"
WARN_QA:append:flsun = " patch-status"
PACKAGE_ARCH:flsun = "${MACHINE_ARCH}"
