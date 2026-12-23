# Flashforge's X2600 printers: what their machine confs have in common.
# Required by meta-<printer>'s conf/machine/<printer>.conf, which adds
# KILN_PRINTER, the image types and the kernel's and U-Boot's board values.
#
# The family's override goes in before the SoC's (x2600.inc prepends "x2600:"
# in front of it): x2600:...:ffx2600:<machine>. The rightmost override wins,
# so a :ffx2600 value beats a :x2600 one, and the printer's beats both.
MACHINEOVERRIDES =. "ffx2600:"
require conf/machine/include/x2600.inc

# board/common/users.table (Buildroot's ids for these printers): this
# layer's static id tables, klipper 101:103, chrony 100:101, dbus 102:102 as
# in the Buildroot images
KILN_KLIPPER_UID = "101"
KILN_KLIPPER_GID = "103"
USERADD_UID_TABLES = "files/kiln-passwd-ad5x"
USERADD_GID_TABLES = "files/kiln-group-ad5x"

# Squashfs with LZO: what the stock 5.10 kernel reads (BR2_TARGET_ROOTFS_
# SQUASHFS4_LZO). Buildroot's mksquashfs: 128 KiB blocks, LZO's default level
EXTRA_IMAGECMD:squashfs-lzo = "-b 131072"
# The 100 MiB slot (KILN_SLOT_MAX_BYTES, x2600.inc) checked on this file
KILN_SLOT_FSTYPE = "squashfs-lzo"

# Debug console ttyS0 at 115200 (BR2_TARGET_GENERIC_GETTY_PORT): the images
# install Buildroot's own inittab (files/inittab), so OE's busybox-inittab
# adds no getty of its own, and none on the framebuffer's tty1 (HelixScreen
# owns /dev/fb0)
SERIAL_CONSOLES = ""
USE_VT = "0"

# ?=: the machine conf is parsed after conf/multiconfig/<machine>-
# recovery.conf, which sets the recovery's own fragment
KILN_BUSYBOX_FRAGMENTS ?= "${KILN_SRC}/buildroot/board/common/busybox.fragment"

# The recovery OS's SWUpdate: Kiln's Buildroot has 2025.05, meta-swupdate
# (wrynose) 2026.05.2 / 2026.12.1 / git: the 2026.05 LTS branch, the oldest
# one there. Its defconfig here (dynamic-layers/swupdate) is for this version
PREFERRED_VERSION_swupdate = "2026.05.2"

# Recipes debugged most: their work folders stay after a build (kiln.conf)
KILN_RM_WORK_EXCLUDE += "flashforge-x2600 helixscreen kiln-recovery \
	flashforge-x2600-recovery kiln-recovery-ui"
