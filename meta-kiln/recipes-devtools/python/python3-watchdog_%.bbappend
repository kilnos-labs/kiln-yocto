# Buildroot's python-watchdog: no PyYAML (only watchmedo's tricks files use it)
RDEPENDS:${PN}:remove:kiln = "python3-pyyaml"
