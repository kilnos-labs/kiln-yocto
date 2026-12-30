SUMMARY = "The FLSUN T1 Pro's card image and update, by Kiln's post-image.sh and image/assemble.sh"
inherit kiln-flsun-card
COMPATIBLE_MACHINE = "flsunt1"
KILN_CARD_ENV = "T1"
KILN_CARD_READS += "boot-image usb-install"
KILN_CARD_LOADER = "flsunt1-bootloader"
KILN_CARD_IMAGES = "zImage rv1109-flsun-t1pro.dtb"
KILN_CARD_TARGET += "./usr/share/kiln/ram-tool.cpio.gz"
do_deploy[depends] += "u-boot-kiln-flsunt1:do_deploy virtual/kernel:do_deploy"
# Licence files and the image's manifests of all that goes in
do_build[depends] += "kiln-image-flsunt1:do_build u-boot-kiln-flsunt1:do_build rkbin-flsunt1:do_build"
