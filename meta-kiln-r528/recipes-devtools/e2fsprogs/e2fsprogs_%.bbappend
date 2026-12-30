# What Buildroot's e2fsprogs leaves out (debugfs, e2image, e4defrag,
# e2initrd_helper) and e2scrub.conf in packages of their own, which nothing
# installs (as meta-kiln-x2600)
PACKAGES:prepend:r528 = "${PN}-debugfs ${PN}-e2image ${PN}-e4defrag ${PN}-initrd-helper ${PN}-e2scrub-conf "
FILES:${PN}-debugfs:r528 = "${base_sbindir}/debugfs"
FILES:${PN}-e2image:r528 = "${base_sbindir}/e2image"
FILES:${PN}-e4defrag:r528 = "${base_sbindir}/e4defrag"
FILES:${PN}-initrd-helper:r528 = "${libdir}/e2initrd_helper"
FILES:${PN}-e2scrub-conf:r528 = "${sysconfdir}/e2scrub.conf"
