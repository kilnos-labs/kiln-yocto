# Kernel settings for the X2600 printers that run Kiln's Ingenic 6.6 kernel
# (Kiln OS buildroot/package/ad5x-kernel66): require this from the machine
# conf (ad5x.conf; later creator5.conf with KILN_KERNEL_BOARD = "creator5"
# set before the require).

PREFERRED_PROVIDER_virtual/kernel = "linux-kiln-x2600"
PREFERRED_VERSION_linux-kiln-x2600 ?= "6.6%"

# build.sh's BOARD: device tree, config fragments, patches/<board> and the
# release suffix (ad5x: 6.6.164-rt86-ad5x; creator5: 6.6.164-rt86-c5).
# KILN_KERNEL_MCU = "1": the Creator 5 tree with the MCU boards' serial
# ports (creator5-mcu.dts), as ad5x-kernel66.mk sets for the Creator 5.
KILN_KERNEL_BOARD ??= "ad5x"
KILN_KERNEL_MCU ??= "0"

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
