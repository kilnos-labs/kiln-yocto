# Platform Ingenic X2600 (AD5X, Creator 5): what follows from the chip.
require conf/machine/include/tune-xburst2.inc
MACHINEOVERRIDES =. "x2600:"
MACHINE_FEATURES = "serial usbhost ext2 vfat"
SERIAL_CONSOLES ?= "115200;ttyS2"
