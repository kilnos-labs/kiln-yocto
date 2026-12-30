# Platform Allwinner A133 (buildroot/platform/a133): 4x Cortex-A53 that run
# a 32-bit system (ARMv7-A, hard float, NEON-VFPv4: Buildroot's
# BR2_cortex_a7) under an arm64 kernel. The tune is the RV1126's, so both
# platforms share their packages; the kernel and the boot loader are AArch64
# code from Arm's bare-metal toolchain, not from this tune.
DEFAULTTUNE ?= "cortexa7hf-neon-vfpv4"
require conf/machine/include/arm/armv7a/tune-cortexa7.inc
MACHINEOVERRIDES =. "a133:"
MACHINE_FEATURES = "serial usbhost ext2 vfat wifi alsa bluetooth"
KERNEL_IMAGETYPE = "Image"
