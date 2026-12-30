# Platform Rockchip RV1126 / RV1109 (buildroot/platform/rv1126): Cortex-A7
# with NEON and VFPv4, hard float, glibc, little-endian, ARM instructions
# (BR2_cortex_a7, BR2_ARM_FPU_NEON_VFPV4, BR2_ARM_EABIHF). oe-core's own
# tune: every kernel here is newer than glibc's oldest (OLDEST_KERNEL 5.15),
# so the packages are shared with the A133's (meta-kiln-a133).
DEFAULTTUNE ?= "cortexa7hf-neon-vfpv4"
require conf/machine/include/arm/armv7a/tune-cortexa7.inc
MACHINEOVERRIDES =. "rv1126:"
MACHINE_FEATURES = "serial usbhost ext2 vfat wifi"
KERNEL_IMAGETYPE = "zImage"
