# Platform Ingenic X2600 (AD5X, Creator 5): what follows from the chip.
require conf/machine/include/tune-xburst2.inc
MACHINEOVERRIDES =. "x2600:"
MACHINE_FEATURES = "serial usbhost ext2 vfat"
SERIAL_CONSOLES ?= "115200;ttyS2"
# Kiln's A/B system slot on the X2600 printers (AD5X, Creator 5): 100 MiB,
# checked against the compressed image by kiln-image.bbclass
KILN_SLOT_MAX_BYTES ??= "104857600"
# The rootfs first runs on the printers' stock Linux 5.10 (the AD5X's
# 5.10.186): the init scripts (BusyBox, insmod) start there and only then
# chainload the 6.6 kernel. Wrynose's glibc defaults to OLDEST_KERNEL 5.15 and
# would stop every program on 5.10 ("FATAL: kernel too old"); Buildroot's
# toolchain uses 5.10 headers for the same reason. Set for the platform, so
# glibc's signature is the same for every xburst2 machine
OLDEST_KERNEL = "5.10"
