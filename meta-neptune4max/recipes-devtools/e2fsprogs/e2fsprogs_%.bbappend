# /etc/e2scrub.conf (e2scrub's settings; e2scrub itself is in its own
# package, not installed): not in Buildroot's Neptune 4 Max images (system
# or recovery), and the same bytes as the AD5X stock firmware's, so Kiln's
# vendor-free check with the stock reference (tools/release.sh
# --neptune4max) counts it as a Flashforge file. Its own package, which
# nothing installs, as on the AD5X (meta-ad5x's e2fsprogs bbappend)
PACKAGES:prepend:neptune4max = "${PN}-e2scrub-conf "
FILES:${PN}-e2scrub-conf:neptune4max = "${sysconfdir}/e2scrub.conf"
