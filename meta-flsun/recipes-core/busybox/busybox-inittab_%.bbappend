# ttyrun starts OE's getty lines for SERIAL_CONSOLES; these images use
# Buildroot's inittab (getty by BusyBox itself) and no ttyrun
RDEPENDS:${PN}:remove:flsun = "ttyrun"
