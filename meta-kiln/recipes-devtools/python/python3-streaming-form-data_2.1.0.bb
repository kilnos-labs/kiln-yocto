SUMMARY = "Streaming parser for multipart/form-data (Moonraker)"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://LICENSE.txt;md5=0cf3746abe7520a6d19dbbeb18832eb0"
PYPI_PACKAGE = "streaming_form_data"
UPSTREAM_CHECK_PYPI_PACKAGE = "${PYPI_PACKAGE}"
SRC_URI[sha256sum] = "2c5c81fc9c451ea133083bc6da959f87e9b91fba3effe99411f1f90461ea7c5b"
inherit pypi python_setuptools_build_meta kiln-patches
KILN_PATCH_PKG = "python-streaming-form-data"
RDEPENDS:${PN} = "python3-core python3-aiofiles python3-asyncio"
