# helixscreen.mk's armv7 settings (BR2_arm; why each: comments there).
# Upstream's armv7 target for Buildroot-like toolchains (mk/cross.mk), with
# the unified armv7 target's platform key and font sizes (FONT_TIERS also
# sets the largest panel the build is for)
HELIX_PLATFORM:r528 = "ad5m-br"
HELIX_PLATFORM_DEFINE:r528 = "HELIX_PLATFORM_ARMV7"
# The tune passes the CPU's flags too; -mtune is the part it has as -mcpu
HELIX_CPU_CFLAGS:r528 = "-march=armv7-a -mfpu=neon-vfpv4 -mfloat-abi=hard -mtune=cortex-a7"
# On the command line these win over mk/cross.mk's. The IFS and label
# printer code is needed to link; it does nothing without the hardware
EXTRA_OEMAKE:append:r528 = " TARGET_ARCH=armv7-a \
	'FONT_TIERS=micro tiny medium large' HELIX_HAS_IFS=1 HELIX_HAS_LABEL_PRINTER=1"
# The update checker's name for this build is the platform key's
do_install:append:r528() {
	sed -i 's/helixscreen-ad5m-br\.zip/helixscreen-armv7.zip/' ${H}/release_info.json
	grep -q 'helixscreen-armv7\.zip' ${H}/release_info.json
}
