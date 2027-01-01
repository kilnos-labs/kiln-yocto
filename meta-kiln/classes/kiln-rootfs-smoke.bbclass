# Boot smoke check of every Kiln OS image (system and recovery, every
# machine): the finished root filesystem is checked with its own programs
# under qemu-user (lib/kiln/rootfs_smoke.py):
#   - nsswitch.conf names only NSS modules the image has
#   - root and every user the start scripts and nginx.conf run as resolve
#     (BusyBox id through the image's NSS; every passwd/group entry through
#     Python's pwd/grp where the image has Python)
#   - every program the S-scripts run exists, and its libraries and
#     interpreter load (the image's dynamic loader --list, as ldd)
#   - boot confirmation helpers, and /etc/kiln-content-id == the final tree's
# Any problem fails the build. Added for the AD5X Yocto trial's first
# boot, where no user resolved (nsswitch "compat" without libnss_compat):
# dropbear refused root, nginx and Klipper/Moonraker didn't start.
#
# KILN_SMOKE_OPTIONAL: commands an image's start scripts may call that it
# doesn't ship (paths of another printer, called only behind a check).
# Images add to it with :append (this class comes in by IMAGE_CLASSES,
# after the recipe). taskset: S61klipper's CPU pinning, only where
# /run/kiln/klippy-cpu exists (not on the AD5X, which has no taskset).
# kiln-sound-pcm: S70helixscreen's, only with a GPIO buzzer or a sound card
# in device.toml (the V400, whose image takes it off this list).

inherit qemu

KILN_SMOKE_OPTIONAL = "taskset /usr/libexec/kiln-sound-pcm"

do_kiln_rootfs_smoke[depends] += "qemu-native:do_populate_sysroot"
do_kiln_rootfs_smoke[prefuncs] += "extend_recipe_sysroot"
# Under pseudo, as do_image: the file modes the image gets (and Kiln's
# content ID hashed: /etc/kiln-content-id), not the build user's copies
# (pseudo keeps owner read/write on disk: sudo 4111 is 4711 there)
do_kiln_rootfs_smoke[fakeroot] = "1"
do_kiln_rootfs_smoke[vardeps] += "KILN_SMOKE_OPTIONAL"
# the check itself is a lib module (not in the signature by itself)
do_kiln_rootfs_smoke[file-checksums] += "${KILN_META_DIR}/lib/kiln/rootfs_smoke.py:True"
python do_kiln_rootfs_smoke() {
    import kiln.rootfs_smoke
    root = d.getVar("IMAGE_ROOTFS")
    qemu = os.path.join(d.getVar("STAGING_BINDIR_NATIVE"), qemu_target_binary(d))
    if not os.path.exists(qemu):
        bb.fatal("kiln-rootfs-smoke: %s not found" % qemu)
    problems, notes = kiln.rootfs_smoke.check(root, qemu, (d.getVar("KILN_SMOKE_OPTIONAL") or "").split())
    for n in notes:
        bb.note("kiln-rootfs-smoke: " + n)
    for p in problems:
        bb.error("kiln-rootfs-smoke: " + p)
    if problems:
        bb.fatal("kiln-rootfs-smoke: %d problem(s) in %s" % (len(problems), d.getVar("PN")))
    bb.plain("kiln-rootfs-smoke: %s PASS (%s)" % (d.getVar("PN"), notes[-1] if notes else ""))
}
addtask kiln_rootfs_smoke after do_image before do_image_complete
