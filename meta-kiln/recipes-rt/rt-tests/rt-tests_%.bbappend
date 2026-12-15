# Buildroot's image has no bash: rt-tests' few bash scripts are unused there
RDEPENDS:${PN}:remove = "bash"
