# Kernel settings for the X2600 printers that run Kiln's Ingenic 6.6 kernel
# (Kiln OS buildroot/package/ad5x-kernel66): the machine conf requires this
# and sets the board's values, which have no default here (without them
# linux-kiln-x2600 is skipped):
# - KILN_KERNEL_BOARD: build.sh's BOARD (patches/<board>, the xImage's name)
# - KILN_KERNEL_TAG: the release's suffix (6.6.165-rt87-<tag>)
# - KILN_KERNEL_FRAGMENTS: the config fragments, in merge order
# - KILN_KERNEL_DTS: the device tree, x2600/<file>.dts
# KILN_MAINLINE_BOARD: the same for linux-kiln-ad5x-mainline (7.3), only
# for a printer whose device tree is in kernel-mainline.

PREFERRED_PROVIDER_virtual/kernel = "linux-kiln-x2600"
PREFERRED_VERSION_linux-kiln-x2600 ?= "6.6%"

# The kernel make target; the recipe wraps it into Kiln's xImage
# (legacy uImage, load = entry = 0x80f00000, at most 8 MiB, as build.sh and
# chainload.ko expect) and installs it as /usr/lib/ad5x/kernel66/xImage
# (package ad5x-kernel66).
KERNEL_IMAGETYPE = "zImage"
KILN_KERNEL_LOADADDR = "0x80f00000"
KILN_KERNEL_MAX_BYTES = "8388608"
# The same address for anything that uses OE's own uImage variables
UBOOT_ENTRYPOINT = "0x80f00000"
UBOOT_LOADADDRESS = "0x80f00000"

# Nothing under /boot: linux-kiln-x2600 clears kernel-base's RRECOMMENDS
# itself (a global setting here made every kernel recipe warn).

# OLDEST_KERNEL = "5.10" (the rootfs starts on the stock 5.10 kernel): in
# x2600.inc, for the whole platform.
