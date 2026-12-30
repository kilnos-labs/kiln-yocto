# The vendor kernel has no inotify (CONFIG_INOTIFY_USER off): udevd runs
# without it (Kiln's patches/ad5m/eudev, whose files have no Upstream-Status
# line: a warning, as in kiln-patches.bbclass)
SRC_URI:append:r528 = " file://${KILN_SRC}/buildroot/patches/ad5m/eudev/0001-udevd-run-without-inotify.patch"
ERROR_QA:remove:r528 = "patch-status"
WARN_QA:append:r528 = " patch-status"
# Buildroot's eudev links libkmod and nothing more; OE's RDEPENDS on kmod,
# whose links would replace BusyBox's (as meta-kiln-x2600)
RDEPENDS:${PN}:remove:r528 = "kmod"
