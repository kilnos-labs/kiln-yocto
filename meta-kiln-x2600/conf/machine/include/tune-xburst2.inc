# Ingenic XBurst2 (X2600): MIPS32r5, little-endian, o32, hard float with a
# 64-bit FPU (FR=1), NaN2008. The same flags as Kiln's Buildroot toolchain
# (BR2_mips_32r5, BR2_MIPS_FP32_MODE_64, BR2_MIPS_ENABLE_NAN_2008):
#   -march=mips32r5 -mabi=32 -mnan=2008 -mfp64 -EL
DEFAULTTUNE ?= "xburst2"

require conf/machine/include/mips/tune-mips32r2.inc

TUNEVALID[mips32r5] = "MIPS32 release 5"
TUNECONFLICTS[mips32r5] = "n64 n32 mips32 mips32r2 r6 fpu-soft"
TUNE_CCARGS .= "${@bb.utils.contains('TUNE_FEATURES', 'mips32r5', ' -march=mips32r5', '', d)}"

TUNEVALID[fp64] = "64-bit FPU registers (FR=1, -mfp64)"
TUNECONFLICTS[fp64] = "fpu-soft"
TUNE_CCARGS .= "${@bb.utils.contains('TUNE_FEATURES', 'fp64', ' -mfp64', '', d)}"

TUNEVALID[nan2008] = "IEEE 754-2008 NaN encoding (-mnan=2008)"
TUNECONFLICTS[nan2008] = "fpu-soft"
TUNE_CCARGS .= "${@bb.utils.contains('TUNE_FEATURES', 'nan2008', ' -mnan=2008', '', d)}"

AVAILTUNES += "xburst2"
TUNE_FEATURES:tune-xburst2 = "${TUNE_FEATURES:tune-mipsel} mips32r5 fp64 nan2008"
MIPSPKGSFX_VARIANT:tune-xburst2 = "xburst2el"
PACKAGE_EXTRA_ARCHS:tune-xburst2 = "xburst2el"
# qemu-user (postinsts, tests): a CPU with MIPS32r5, FR=1 and NaN2008, as
# Kiln's own Buildroot tests use (tools/test_kiln_agent.sh)
QEMU_EXTRAOPTIONS:tune-xburst2 = " -cpu P5600"

MACHINEOVERRIDES =. "${@bb.utils.contains('TUNE_FEATURES', 'nan2008', 'mipsnan2008:', '', d)}"
