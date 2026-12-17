# Buildroot's kmod (eudev's libkmod) has no xz support (no xz in the image);
# Kiln's kernels are built without modules, so nothing is compressed
PACKAGECONFIG:remove:kiln = "xz"
