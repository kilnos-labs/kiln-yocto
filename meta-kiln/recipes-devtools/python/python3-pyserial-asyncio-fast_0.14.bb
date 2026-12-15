SUMMARY = "Fast asyncio support for pyserial (Moonraker, nextion)"
LICENSE = "BSD-3-Clause"
LIC_FILES_CHKSUM = "file://LICENSE.txt;md5=9a79418f241689e78034391d51162d24"
PYPI_PACKAGE = "pyserial-asyncio-fast"
SRC_URI = "https://files.pythonhosted.org/packages/17/06/eaf0093b95a6962b72b85d5bb712c3ade436ea5ad9967c3d0e0f6e476031/pyserial-asyncio-fast-${PV}.tar.gz"
SRC_URI[sha256sum] = "09ad7f2886969da3df064e93fd47ceab47ad91144ec80e103c5cf97bb0038908"
S = "${UNPACKDIR}/pyserial-asyncio-fast-${PV}"
inherit python_setuptools_build_meta
RDEPENDS:${PN} = "python3-core python3-asyncio python3-pyserial"
