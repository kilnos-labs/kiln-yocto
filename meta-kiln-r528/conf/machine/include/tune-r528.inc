# Allwinner R528 (sun8iw20p1, the T113's family): 2x Cortex-A7, ARM
# instructions, NEON and VFPv4, hard float, as platform/r528 in Kiln's
# Buildroot (BR2_cortex_a7, BR2_ARM_FPU_NEON_VFPV4, BR2_ARM_EABIHF).
# oe-core's cortexa7hf-neon-vfpv4 under a name of its own: the printer's 5.4
# kernel needs another glibc (r528.inc, OLDEST_KERNEL) than the other
# Cortex-A7 printers' newer kernels, and packages of the two must not mix in
# one TMPDIR (docs/printer-interface.md, "Same tune")
DEFAULTTUNE ?= "r528hf"
require conf/machine/include/arm/armv7a/tune-cortexa7.inc
AVAILTUNES += "r528hf"
ARMPKGARCH:tune-r528hf = "r528"
TUNE_FEATURES:tune-r528hf = "${TUNE_FEATURES:tune-cortexa7hf-neon-vfpv4}"
PACKAGE_EXTRA_ARCHS:tune-r528hf = "r528hf-neon-vfpv4"
