# The U1's Klipper is Snapmaker's, from its published GPL source (firmware
# 2.2.0): the four heads, the feeders, the inductance probe and the RFID
# readers are its own modules on a mainline Klipper of July 2024. Kiln's
# extras go on top as for every printer; the patches are the printer's
# (buildroot/patches/snapmakeru1/klipper), not the shared ones, which are
# made for Kiln's Klipper.
KILN_PATCH_DIRS:snapmakeru1 = "snapmakeru1"
SRC_URI:snapmakeru1 = "git://github.com/Snapmaker/u1-klipper.git;protocol=https;nobranch=1 \
           file://klipper/;subdir=kiln ${@kiln_patch_uris(d)}"
SRCREV:snapmakeru1 = "ec74215dee209a47fcde0f5db42894fd1d4f2532"
KLIPPER_DESCRIBE:snapmakeru1 = "v0.12.0-u1-2.2.0"
RDEPENDS:${PN}:append:snapmakeru1 = " python3-spidev python3-gpiod python3-cryptography python3-paho-mqtt"
