# Buildroot installs glibc's libraries a program needs, not the compatibility
# ones: libnsl, libnss_compat and libBrokenLocale (none in its X2600
# images). OE's libc6 carries them; here a package of their own, which a
# program linking one of them still pulls in by its shlib dependency
PACKAGES:prepend:x2600 = "${PN}-compat-libs "
FILES:${PN}-compat-libs:x2600 = "${base_libdir}/libnsl*.so.* ${base_libdir}/libnss_compat*.so.* \
	${base_libdir}/libBrokenLocale*.so.*"
