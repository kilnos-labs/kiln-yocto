# Platform Allwinner R528 (buildroot/platform/r528): what follows from the
# chip and the oldest kernel its printers run.
require conf/machine/include/tune-r528.inc
MACHINEOVERRIDES =. "r528:"
MACHINE_FEATURES = "serial usbhost ext2 vfat"
# The vendor kernel is 5.4.61. Wrynose's glibc defaults to 5.15 and then
# leaves out its fallbacks for system calls 5.4 doesn't have (close_range,
# faccessat2). Buildroot gets the same with 5.4 kernel headers: there the
# headers' version is glibc's --enable-kernel. OE sets it by itself, so the
# headers stay oe-core's, as on the X2600 (5.10)
OLDEST_KERNEL = "5.4"
