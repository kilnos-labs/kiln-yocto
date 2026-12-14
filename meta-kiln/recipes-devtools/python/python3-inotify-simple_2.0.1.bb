SUMMARY = "A simple wrapper around inotify (Moonraker)"
LICENSE = "BSD-2-Clause"
LIC_FILES_CHKSUM = "file://LICENSE;md5=28a8c10291bba0bc0f8b9d5e87c0d826"
PYPI_PACKAGE = "inotify_simple"
UPSTREAM_CHECK_PYPI_PACKAGE = "${PYPI_PACKAGE}"
SRC_URI[sha256sum] = "f010bbbd8283bd71a9f4eb2de94765804ede24bd47320b0e6ef4136e541cdc2c"
inherit pypi python_setuptools_build_meta
RDEPENDS:${PN} = "python3-core python3-ctypes python3-io"
