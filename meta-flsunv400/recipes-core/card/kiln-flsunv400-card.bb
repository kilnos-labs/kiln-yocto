SUMMARY = "The FLSUN V400's card image and update, by Kiln's post-image.sh and image/assemble.sh"
inherit kiln-flsun-card
COMPATIBLE_MACHINE = "flsunv400"
KILN_CARD_ENV = "V400"
KILN_CARD_LOADER = "flsunv400-bootloader"
do_deploy[depends] += "u-boot-kiln-flsunv400:do_deploy"
# Licence files and the image's manifests of all that goes in
do_build[depends] += "kiln-image-flsunv400:do_build u-boot-kiln-flsunv400:do_build"
