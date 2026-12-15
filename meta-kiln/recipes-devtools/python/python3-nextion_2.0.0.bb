SUMMARY = "Nextion/TJC serial display library (display_connector)"
LICENSE = "LGPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=3000208d539ec061b899bce1d9ce9404"
PYPI_PACKAGE = "nextion"
SRC_URI[sha256sum] = "a9030ca1f48a7365b22d7e07d46a917ff8d2cd3849b2764759cf405260bacd06"
inherit pypi python_setuptools_build_meta
RDEPENDS:${PN} = "python3-core python3-asyncio python3-logging python3-pyserial-asyncio-fast"
