# Buildroot's python-can (package/python-can): no aenum, msgpack or setuptools
# in that image; the interfaces Kiln uses (socketcan) don't import them
RDEPENDS:${PN}:remove:kiln = "python3-aenum python3-msgpack python3-setuptools"
