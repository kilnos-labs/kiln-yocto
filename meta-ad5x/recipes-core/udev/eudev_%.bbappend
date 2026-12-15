# Buildroot's eudev links libkmod and nothing more: module loading by
# BusyBox's modprobe/insmod (S11modules), no kmod program on the X2600
# images (neither image has /usr/bin/kmod). OE's eudev RDEPENDS on kmod,
# whose alternatives would also replace BusyBox's module links
RDEPENDS:${PN}:remove:x2600 = "kmod"
