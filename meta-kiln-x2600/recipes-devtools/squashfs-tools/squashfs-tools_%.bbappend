# The recovery OS repacks and checks LZO squashfs images (mksquashfs,
# unsquashfs): Buildroot's BR2_PACKAGE_SQUASHFS_LZO with gzip, nothing else
PACKAGECONFIG:class-target:x2600 = "gzip lzo"
