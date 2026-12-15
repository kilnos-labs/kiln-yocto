# Buildroot's python3 (BR2_PACKAGE_PYTHON3_*): no readline/editline, no gdbm
PACKAGECONFIG:remove = "editline gdbm"
# Buildroot's python3 is configured with --disable-test-modules (no _test*,
# xxlimited, _ctypes_test extension modules)
EXTRA_OECONF += "--disable-test-modules"
