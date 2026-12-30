# Platform Rockchip RK3562 (buildroot/platform/rk3562): 4x Cortex-A53 with
# CRC and crypto (-mcpu=cortex-a53+crc+crypto), glibc, little-endian. The
# tune is the RK3328's, so both platforms share their packages.
DEFAULTTUNE ?= "cortexa53-crypto"
require conf/machine/include/arm/armv8a/tune-cortexa53.inc
# Buildroot's layout: /lib and /usr/lib (lib64 a link), so Kiln's scripts'
# paths stay the same
BASE_LIB:tune-cortexa53-crypto = "lib"
MACHINEOVERRIDES =. "rk3562:"
MACHINE_FEATURES = "serial usbhost ext2 vfat wifi"
KERNEL_IMAGETYPE = "Image"
