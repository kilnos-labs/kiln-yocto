# /etc/e2scrub.conf in its own package, which nothing installs: not in Kiln's
# images (as meta-kiln-rk3328)
PACKAGES:prepend:a133 = "${PN}-e2scrub-conf "
FILES:${PN}-e2scrub-conf:a133 = "${sysconfdir}/e2scrub.conf"
