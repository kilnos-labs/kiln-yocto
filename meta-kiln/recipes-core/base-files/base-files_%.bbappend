# Kiln OS's /etc/nsswitch.conf: users, groups and hosts from the files in
# /etc (as the Buildroot images), for every machine. OE's default says
# "compat" for passwd, group and shadow, and libnss_compat.so.2 isn't
# shipped (meta-kiln-x2600's glibc bbappend puts it in an unshipped package):
# no user resolved on the AD5X. kiln-rootfs-smoke checks every image.
FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"
