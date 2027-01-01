SUMMARY = "Kiln OS system image for the FLSUN V400 (flsunv400_defconfig)"
DESCRIPTION = "The ext4 for one 1 GiB A/B slot of the card, with its arm64 kernel, device tree \
and boot script in /boot; kiln-flsunv400-card makes the card image and the update from it."
require recipes-core/images/kiln-image-flsun.inc
KILN_FLSUN_PACKAGES = "flsunv400-system linux-kiln-flsunv400 \
	bluez5-noinst-tools alsa-utils-amixer alsa-utils-aplay evtest i2c-tools"
COMPATIBLE_MACHINE = "flsunv400"

# board/flsunv400/post-build.sh puts the kernel in from its build's folder
# (the same files as the package's, which lists it in the manifests)
do_rootfs[depends] += "virtual/kernel:do_deploy"
KILN_POST_BUILD_ENV += "V400_KERNEL_OUT=${DEPLOY_DIR_IMAGE}/flsunv400-kernel"
# The kernel's recipe ran depmod; OE's step wants its own kernel class
USE_DEPMOD = "0"

# This printer's own player for the screen's sounds: it has to be there
KILN_SMOKE_OPTIONAL:remove = "/usr/libexec/kiln-sound-pcm"
