# The compatibility libraries, which Buildroot's images don't have, in a
# package of their own (as meta-kiln-x2600)
PACKAGES:prepend:r528 = "${PN}-compat-libs "
FILES:${PN}-compat-libs:r528 = "${base_libdir}/libnsl*.so.* ${base_libdir}/libnss_compat*.so.* \
	${base_libdir}/libBrokenLocale*.so.*"
