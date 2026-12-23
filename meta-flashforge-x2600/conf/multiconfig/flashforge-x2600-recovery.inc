# The recovery OS of Flashforge's X2600 printers (Buildroot: platform/x2600 +
# board/<printer>-recovery, not board/common), required by each printer's
# conf/multiconfig/<machine>-recovery.conf: the same machine and distro, its
# own TMPDIR so that BusyBox can have the recovery's config; everything else
# comes from the shared sstate. One copy, so the tune's packages below are
# the same for every printer
TMPDIR = "${KILN_RECOVERY_TMPDIR}"
KILN_VARIANT = "recovery"
# board/common/recovery/busybox.fragment on Buildroot's busybox.config
KILN_BUSYBOX_FRAGMENTS = "${KILN_SRC}/buildroot/board/common/recovery/busybox.fragment"
# Buildroot's recovery packages where OE's defaults are bigger (the
# Buildroot-vs-Yocto file compare, docs in the image recipe):
# - wpa_supplicant: Buildroot's .config (internal TLS, no D-Bus: the
#   wpa-supplicant bbappend picks wpa_supplicant-ad5x-recovery.config)
PACKAGECONFIG:pn-wpa-supplicant = ""
# - libkmod (eudev's) without OpenSSL: module signatures are not read here
PACKAGECONFIG:pn-kmod = "zlib xz"
