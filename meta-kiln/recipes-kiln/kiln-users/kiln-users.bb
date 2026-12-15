SUMMARY = "Kiln OS users (board/<printer>/users.table)"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"
inherit useradd
# Not allarch: the ids are the machine's (KILN_KLIPPER_UID/GID and its static
# id tables), so the package differs between printers
PACKAGE_ARCH = "${MACHINE_ARCH}"
INHIBIT_DEFAULT_DEPS = "1"
# Klipper runs as its own user; dialout for the board UARTs and USB MCUs.
# The machine sets the ids (the Neptune 4 Max: 1000/1000 as Neptune OS; the
# AD5X: 101/103)
KILN_KLIPPER_UID ??= "101"
KILN_KLIPPER_GID ??= "103"
USERADD_PACKAGES = "${PN}"
GROUPADD_PARAM:${PN} = "-g ${KILN_KLIPPER_GID} klipper"
USERADD_PARAM:${PN} = "-u ${KILN_KLIPPER_UID} -g klipper -G dialout,tty -d /home/klipper -m -s /bin/sh -c Klipper klipper"
ALLOW_EMPTY:${PN} = "1"
