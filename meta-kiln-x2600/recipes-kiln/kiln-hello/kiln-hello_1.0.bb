SUMMARY = "X2600 toolchain smoke test program"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"
SRC_URI = "file://kiln-hello.c"
S = "${UNPACKDIR}"
do_compile() {
	${CC} ${CFLAGS} ${LDFLAGS} -o kiln-hello kiln-hello.c -lm
}
do_install() {
	install -Dm 0755 kiln-hello ${D}${bindir}/kiln-hello
}
