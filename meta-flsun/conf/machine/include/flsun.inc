# FLSUN's printers: what their machine confs have in common. Required by
# meta-<printer>'s conf/machine/<printer>.conf BEFORE its SoC's include
# (rv1126.inc, a133.inc), so the overrides are rv1126:flsun:flsunt1.
MACHINEOVERRIDES =. "flsun:"

# board/common/users.table (Buildroot's ids): klipper 101:103, as the X2600
# printers', chrony 100:101, dbus 102:102
KILN_KLIPPER_UID = "101"
KILN_KLIPPER_GID = "103"
USERADD_UID_TABLES = "files/kiln-passwd-flsun"
USERADD_GID_TABLES = "files/kiln-group-flsun"

# Root: ext4 without a journal in a 1 GiB slot, mounted read-only
# (BR2_TARGET_ROOTFS_EXT2_*: 512 MiB, label KILNROOT). U-Boot reads the
# kernel and its script from it. The UUID and the hash seed are fixed: the
# same bytes from the same files (root= names the partition, not the UUID)
IMAGE_FSTYPES = "ext4 tar.zst"
IMAGE_ROOTFS_SIZE = "524288"
IMAGE_OVERHEAD_FACTOR = "1.0"
IMAGE_ROOTFS_EXTRA_SPACE = "0"
KILN_FLSUN_ROOT_UUID = "4b494c4e-524f-4f54-8000-4b494c4e0000"
EXTRA_IMAGECMD:ext4 = "-L KILNROOT -O ^has_journal -U ${KILN_FLSUN_ROOT_UUID} -E hash_seed=${KILN_FLSUN_ROOT_UUID}"
# The file system check at the end of OE's command writes the time it ran into
# the superblock (last written, last checked). e2fsck takes the time from
# E2FSCK_TIME (not from SOURCE_DATE_EPOCH, which mke2fs reads): the files' time
IMAGE_CMD:ext4:flsun = "export E2FSCK_TIME=${REPRODUCIBLE_TIMESTAMP_ROOTFS}; oe_mkext234fs ext4 ${EXTRA_IMAGECMD}"
KILN_SLOT_FSTYPE = "ext4"
KILN_SLOT_MAX_BYTES = "1073741824"

# The images install Buildroot's own inittab (files/inittab) with the
# getty on KILN_FLSUN_CONSOLE: no getty of OE's
SERIAL_CONSOLES = ""
USE_VT = "0"

KILN_BUSYBOX_FRAGMENTS ?= "${KILN_SRC}/buildroot/board/common/busybox.fragment"
KILN_RM_WORK_EXCLUDE += "flsun-system kiln-flsun-mcu"
