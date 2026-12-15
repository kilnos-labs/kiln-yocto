# Kiln OS: version recipe pinned to Kiln's Buildroot (2026.02.3 + Kiln) version,
# owner decision 2026-12-14. Based on Wrynose's ncurses_6.6.bb (openembedded-core);
# changes: 6.6 (snapshot tag v6_6) -> 6.6-20251231 (tag v6_6_20251231, one
# snapshot later: C23 warning fixes, infocmp comment fix); all five OE patches
# still apply; COPYING unchanged (md5 checked). ncurses.inc and files/ are
# Wrynose's copies, unchanged.

require ncurses.inc

SRC_URI += "file://0001-tic-hang.patch \
           file://0002-configure-reproducible.patch \
           file://0003-gen-pkgconfig.in-Do-not-include-LDFLAGS-in-generated.patch \
           file://exit_prototype.patch \
           file://0001-do-not-create-symlink-to-terminfo-under-usr-lib.patch \
           "
# commit id corresponds to the revision in package version
SRCREV = "da68e517609ee634f25f8be6fd1d8a1fab428bb3"
EXTRA_OECONF += "--with-abi-version=5"
UPSTREAM_CHECK_GITTAGREGEX = "v(?P<pver>\d+_\d+)$"

# This is needed when using patchlevel versions like 6.1+20181013
CVE_VERSION = "${@d.getVar("PV").split('+')[0]}.${@d.getVar("PV").split('+')[1]}"
