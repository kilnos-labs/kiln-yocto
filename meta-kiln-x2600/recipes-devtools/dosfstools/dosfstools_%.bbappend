# Buildroot's dosfstools in the AD5X recovery: fsck.fat and mkfs.fat (with
# their links) only, no fatlabel (BR2_PACKAGE_DOSFSTOOLS_FATLABEL off).
# fatlabel and dosfslabel in a package of their own
PACKAGES:prepend:x2600 = "${PN}-fatlabel "
FILES:${PN}-fatlabel:x2600 = "${sbindir}/fatlabel ${sbindir}/dosfslabel"
