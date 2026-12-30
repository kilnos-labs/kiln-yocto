SUMMARY = "The Adventurer 5M's first program: starts Kiln OS from the data partition"
DESCRIPTION = "board/ad5m/kiln-start.c. Flashforge's kernel runs it as init, before any \
library can be found: linked statically."
inherit kiln-src
SRC_URI = "file://buildroot/board/ad5m/kiln-start.c"
B = "${WORKDIR}/build"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "ad5m"

do_configure[noexec] = "1"
# post-build.sh's flags without -Werror: OE's FORTIFY_SOURCE and newer GCC
# warn about more
do_compile() {
	${CC} ${CPPFLAGS} ${CFLAGS} -std=gnu11 -Wall -Wextra ${LDFLAGS} -static \
		-o ${B}/kiln-start ${S}/buildroot/board/ad5m/kiln-start.c
	if ${READELF} -lW ${B}/kiln-start | grep -qE 'INTERP|DYNAMIC'; then
		bbfatal "kiln-start is not static"
	fi
}
do_install() {
	install -D -m 0755 ${B}/kiln-start ${D}/usr/lib/kiln/device/kiln-start
}
FILES:${PN} = "/usr/lib/kiln/device/kiln-start"
