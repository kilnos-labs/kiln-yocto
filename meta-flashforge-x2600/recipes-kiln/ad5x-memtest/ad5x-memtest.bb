SUMMARY = "Extended memory mode's high-bank test (package/ad5x-memtest)"
DESCRIPTION = "ad5x-memtest-high (static: it runs early, while it holds most of the free \
memory) and S05ad5x-memtest. Main OS only (platform/x2600 BR2_PACKAGE_AD5X_MEMTEST)."
inherit kiln-src
SRC_URI = "file://buildroot/package/ad5x-memtest/"
P_ = "${S}/buildroot/package/ad5x-memtest"
do_compile() {
	${CC} ${CFLAGS} -Wall -Wextra -O2 -static -o ${B}/ad5x-memtest-high \
		${P_}/src/ad5x-memtest-high.c ${LDFLAGS}
}
do_install() {
	install -D -m 0755 ${B}/ad5x-memtest-high ${D}/usr/sbin/ad5x-memtest-high
	install -D -m 0755 ${P_}/S05ad5x-memtest ${D}${sysconfdir}/init.d/S05ad5x-memtest
}
COMPATIBLE_MACHINE = "ffx2600"
# A static program on purpose (ad5x-memtest.mk): glibc's libc.a is in the
# recipe sysroot (glibc-staticdev's files), nothing to add
