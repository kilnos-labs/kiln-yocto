# Buildroot's python3 (BR2_PACKAGE_PYTHON3_*): no readline/editline, no gdbm
PACKAGECONFIG:remove:kiln = "editline gdbm"
# Buildroot's python3 is configured with --disable-test-modules (no _test*,
# xxlimited, _ctypes_test extension modules)
EXTRA_OECONF:append:kiln = " --disable-test-modules"
# Buildroot's python3 has no _lzma or _zstd (no BR2_PACKAGE_PYTHON3_XZ/ZSTD;
# the image drops their lib-dynload files too, KILN_PYTHON3_DROP): without
# xz and zstd in DEPENDS they are not built, so python3-core and
# python3-compression no longer pull in liblzma and libzstd. Target only:
# python3-native keeps them for the build tools. Marked "n/a" for
# configure (py_cv_module_*): a module only "missing" fails the build
KILN_PY3_NO_XZ_ZSTD = ""
KILN_PY3_NO_XZ_ZSTD:class-target = "xz zstd"
DEPENDS:remove:kiln = "${KILN_PY3_NO_XZ_ZSTD}"
KILN_PY3_DISABLED = ""
KILN_PY3_DISABLED:class-target = "py_cv_module__lzma=n/a py_cv_module__zstd=n/a"
CACHED_CONFIGUREVARS:append:kiln = " ${KILN_PY3_DISABLED}"
