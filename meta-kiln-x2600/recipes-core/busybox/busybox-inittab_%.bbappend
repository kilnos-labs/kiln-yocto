# ttyrun starts OE's getty lines for SERIAL_CONSOLES; the X2600 images use
# Buildroot's inittab (getty on ttyS0 by BusyBox itself) and no ttyrun
RDEPENDS:${PN}:remove:x2600 = "ttyrun"
