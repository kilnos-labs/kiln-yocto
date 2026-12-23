# Kiln's own boot loader on the X2600 printers (recipe ad5x-bootloader,
# meta-kiln-x2600/recipes-bsp/ad5x-bootloader): the machine side. Included by
# the printer's machine conf (ad5x.conf, creator5.conf); a machine without it
# (x2600-smoke) skips the recipe.
#
# Buildroot: package/ad5x-bootloader with BOARD = BR2_KILN_PRINTER. The SPL is
# the same for every X2600 printer; U-Boot proper gets the printer's board
# code and device tree (u-boot/build.sh BOARD=, configs/<board>_defconfig).
# Only the AD5X's recovery OS ships it today (ad5x_recovery_defconfig;
# creator5_recovery_defconfig has it off).
# KILN_UBOOT_BOARD: build.sh's BOARD, from the machine conf (without it the
# recipe is skipped).

# The X2600 boot ROM loads at most 48 blocks of 512 bytes from the eMMC (24
# KiB, header included). Kiln's own check is u-boot/tools/ad5x_spl_image.py
# (MAX_BLOCKS), run by build.sh; the recipe checks spl-mmc.img again
# against this after the build.
KILN_SPL_MAX_BYTES ?= "24576"

PREFERRED_PROVIDER_virtual/bootloader ?= "ad5x-bootloader"
