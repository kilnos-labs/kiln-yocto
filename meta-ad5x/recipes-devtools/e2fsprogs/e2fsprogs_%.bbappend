# Buildroot's e2fsprogs on the X2600 printers (both images) has no debugfs,
# e2image, e4defrag or e2initrd_helper (BR2_PACKAGE_E2FSPROGS_* off): OE's
# main e2fsprogs package carries them. Their own packages, which nothing
# installs; everything else of e2fsprogs stays where it is
PACKAGES:prepend:x2600 = "${PN}-debugfs ${PN}-e2image ${PN}-e4defrag ${PN}-initrd-helper "
FILES:${PN}-debugfs:x2600 = "${base_sbindir}/debugfs"
FILES:${PN}-e2image:x2600 = "${base_sbindir}/e2image"
FILES:${PN}-e4defrag:x2600 = "${base_sbindir}/e4defrag"
FILES:${PN}-initrd-helper:x2600 = "${libdir}/e2initrd_helper"
