# Kernel settings for the X2600 printers that run Kiln's Ingenic 6.6 kernel
# (Kiln OS buildroot/package/ad5x-kernel66): require this from the machine
# conf (ad5x.conf; later creator5.conf with KILN_KERNEL_BOARD = "creator5"
# set before the require).

PREFERRED_PROVIDER_virtual/kernel = "linux-kiln-x2600"
PREFERRED_VERSION_linux-kiln-x2600 ?= "6.6%"

# build.sh's BOARD: device tree, config fragments, patches/<board> and the
# release suffix (ad5x: 6.6.18-rt23-ad5x; creator5: 6.6.18-rt23-c5).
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

# Nothing under /boot: the image's kernel is the xImage above. Without
# this, any kernel-module-* package would pull /boot/zImage-* in through
# kernel-base's RRECOMMENDS.
RRECOMMENDS:kernel-base = ""

# The rootfs first runs on the printer's stock Linux 5.10.186: S00ad5x-kernel
# (BusyBox, insmod, the init scripts) starts there and only then chainloads
# the 6.6 kernel. Wrynose's glibc is built for OLDEST_KERNEL 5.15 and would
# stop every program on 5.10 ("FATAL: kernel too old"). Buildroot's
# toolchain uses 5.10 headers for the same reason. Better in x2600.inc (it
# holds for every X2600 printer and keeps glibc's signature equal for all
# xburst2 machines); here until the owner of x2600.inc moves it.
OLDEST_KERNEL = "5.10"
