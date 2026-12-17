# libnacl (Moonraker's authorization component) loads "libsodium.so" first
# and otherwise asks ctypes.util.find_library, which needs ldconfig. Neither
# Kiln image has ldconfig; Buildroot's ships the libsodium.so link. So the
# link goes into the library package, as in Buildroot's image
FILES_SOLIBSDEV:kiln = ""
FILES:${PN}:append:kiln = " ${libdir}/libsodium.so"
INSANE_SKIP:${PN}:append:kiln = " dev-so"
