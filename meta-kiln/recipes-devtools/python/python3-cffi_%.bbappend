# Buildroot's python-cffi carries no setuptools (only needed to build modules)
RDEPENDS:${PN}:remove:kiln = "python3-setuptools"
