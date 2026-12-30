# Upstream's build for this SoC (mk/cross.mk; the Snapmaker U1), as
# helixscreen.mk's PLATFORM_TARGET
HELIX_PLATFORM:rk3562 = "snapmaker-u1"
# That build plays its sounds through ALSA
DEPENDS:append:rk3562 = " alsa-lib"
