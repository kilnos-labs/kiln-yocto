# The images have Buildroot's inittab with its own getty: no ttyrun (as
# meta-kiln-x2600)
RDEPENDS:${PN}:remove:r528 = "ttyrun"
