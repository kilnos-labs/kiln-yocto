# helixscreen.mk's BR2_arm half: upstream's Buildroot armv7 target with the
# unified armv7 target's platform key and font tiers (micro and tiny: the
# T1's 480x272 panel), the IFS backend (Kiln's patches use it) and the label
# printer code (called with no gate)
HELIX_PLATFORM:flsun = "ad5m-br"
HELIX_PLATFORM_DEFINE:flsun = "HELIX_PLATFORM_ARMV7"
EXTRA_OEMAKE:append:flsun = " 'FONT_TIERS=micro tiny medium large' HELIX_HAS_IFS=1 HELIX_HAS_LABEL_PRINTER=1"
# release_info.json names upstream's armv7 file, not the build target's
do_install:append:flsun() {
	sed -i 's/helixscreen-${HELIX_PLATFORM}\.zip/helixscreen-armv7.zip/' ${H}/release_info.json
	grep -q 'helixscreen-armv7\.zip' ${H}/release_info.json
}
