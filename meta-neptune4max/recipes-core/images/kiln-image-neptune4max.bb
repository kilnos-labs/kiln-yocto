SUMMARY = "Kiln OS main image for the Elegoo Neptune 4 Max (trial)"
LICENSE = "MIT"
inherit kiln-image

# neptune4max_defconfig's packages (the ones with OE recipes so far)
IMAGE_INSTALL = " \
	kernel-image kernel-devicetree \
	busybox busybox-udhcpc buildroot-initscripts buildroot-initscripts-chrony eudev kiln-users kiln-system neptune4max-system \
	dropbear sudo iproute2 iw wpa-supplicant wireless-regdb-static \
	e2fsprogs-e2fsck e2fsprogs-resize2fs e2fsprogs-mke2fs util-linux-sfdisk util-linux-partx \
	ca-certificates tzdata chrony \
	python3-modules klipper moonraker \
	linux-firmware-bcm43430 linux-firmware-cypress-license \
"
