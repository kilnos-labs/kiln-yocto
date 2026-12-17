# Buildroot's e2fsprogs on the X2600 printers (both images) has no debugfs,
# e2image, e4defrag or e2initrd_helper (BR2_PACKAGE_E2FSPROGS_* off): OE's
# main e2fsprogs package carries them. Their own packages, which nothing
# installs; everything else of e2fsprogs stays where it is
PACKAGES:prepend:x2600 = "${PN}-debugfs ${PN}-e2image ${PN}-e4defrag ${PN}-initrd-helper ${PN}-e2scrub-conf "
FILES:${PN}-debugfs:x2600 = "${base_sbindir}/debugfs"
FILES:${PN}-e2image:x2600 = "${base_sbindir}/e2image"
FILES:${PN}-e4defrag:x2600 = "${base_sbindir}/e4defrag"
FILES:${PN}-initrd-helper:x2600 = "${libdir}/e2initrd_helper"
# /etc/e2scrub.conf (e2scrub's settings; e2scrub itself is in its own
# package, not installed): not in Buildroot's images, and the same bytes as
# stock's, so Kiln's vendor-free check with the stock reference
# (check_vendor_free.sh -s, make_install_stick.sh, test_install.sh) counts
# it as a Flashforge file
FILES:${PN}-e2scrub-conf:x2600 = "${sysconfdir}/e2scrub.conf"
