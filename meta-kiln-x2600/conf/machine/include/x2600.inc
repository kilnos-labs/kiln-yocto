# Platform Ingenic X2600 (AD5X, Creator 5): what follows from the chip.
require conf/machine/include/tune-xburst2.inc
MACHINEOVERRIDES =. "x2600:"
MACHINE_FEATURES = "serial usbhost ext2 vfat"
SERIAL_CONSOLES ?= "115200;ttyS2"
# Kiln's A/B system slot on the X2600 printers (AD5X, Creator 5): 100 MiB,
# checked against the compressed image by kiln-image.bbclass
KILN_SLOT_MAX_BYTES ??= "104857600"
