SUMMARY = "kiln-metadata, Moonraker's G-code metadata and 3MF reader in Rust"
DESCRIPTION = "/usr/bin/kiln-metadata: Moonraker patches 0012 and 0013 run it \
first and the Python code after any error. Built from its public source with \
the pinned Rust nightly, as Kiln's Buildroot package kiln-metadata builds it."
HOMEPAGE = "https://github.com/djvalic/kiln-metadata"

# GPL-3.0; it ports parts of Pillow (MIT-CMU, crates/kiln-metadata/src/image,
# csrc/kiln_shim.c) and CPython (PSF-2.0, crates/kiln-py) (THIRD-PARTY.md).
# Linked in: zmij (MIT, the one crates.io crate of Cargo.lock), and std,
# built from rust-src: MIT or Apache-2.0, its compiler-builtins MIT and
# Apache-2.0 with the LLVM exception.
LICENSE = "GPL-3.0-only & MIT-CMU & PSF-2.0 & MIT & (MIT | Apache-2.0) & Apache-2.0-with-LLVM-exception"
LIC_FILES_CHKSUM = "file://LICENSE;md5=db95b6e40dc7d26d8308b6b7375637b6 \
                    file://THIRD-PARTY.md;md5=93a87eede40ee745b2b4b98f6a08855f"

# buildroot/package/kiln-metadata/kiln-metadata.mk (Kiln 78cf80d5). To
# update: the new commit here, then `bitbake -c update_crates kiln-metadata`.
PV = "0.1.0+git"
SRC_URI = "git://github.com/djvalic/kiln-metadata.git;protocol=https;branch=main"
SRCREV = "770281b0af77aba1b6866e9a8abd4ae666295638"

require ${BPN}-crates.inc

inherit kiln_cargo

# build.rs compiles csrc/kiln_shim.c against the sysroot's zlib.h and
# jpeglib.h and links libz and libjpeg (the ones Pillow uses). OE's jpeg is
# libjpeg-turbo (libjpeg.so.62); Kiln's Buildroot image has IJG libjpeg 9
# (libjpeg.so.9). The shim uses only the common libjpeg API.
DEPENDS = "zlib jpeg"
