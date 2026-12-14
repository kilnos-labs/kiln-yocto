# Recipes that install files from the Kiln OS tree (KILN_SRC, one commit of
# the Kiln repository, see scripts/tower-build.sh). file:// URIs on
# directories are checksummed file by file, so a changed Kiln script
# rebuilds only the recipes that ship it.
FILESEXTRAPATHS:prepend := "${KILN_SRC}:${KILN_SRC}/buildroot/package:${KILN_SRC}/buildroot/board:"
LICENSE ?= "GPL-3.0-only"
LIC_FILES_CHKSUM ?= "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891"
S = "${UNPACKDIR}"
