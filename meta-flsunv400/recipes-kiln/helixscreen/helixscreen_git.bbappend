# The V400's pictures in HelixScreen (helixscreen.mk); no filament unit
HELIX_PRINTER_IMAGES:flsunv400 = "flsun-delta*"
HELIX_UNIT_IMAGES:flsunv400 = "none"
# its own patches: sounds and backlight (buildroot/patches/flsunv400)
KILN_HELIX_PATCH_DIRS:flsunv400 = "shared flsunv400"
# Its image has a sound card and aplay: the screen's sounds as a PCM stream
# to kiln-sound-pcm (helixscreen.mk)
EXTRA_OEMAKE:append:flsunv400 = " HELIX_PCM_PIPE=yes"
