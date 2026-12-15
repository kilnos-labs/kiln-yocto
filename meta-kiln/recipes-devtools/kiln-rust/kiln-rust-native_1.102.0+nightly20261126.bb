SUMMARY = "Pinned Rust nightly (rustc, cargo, host std, rust-src) for Kiln's Rust programs"
DESCRIPTION = "Rust's own dist files of one nightly, as Kiln's Buildroot \
package kiln-rust installs them (buildroot/package/kiln-rust/kiln-rust.mk, \
kiln-rust.hash): rustc, cargo, std for the build machine and rust-src, in \
their own prefix ${libdir}/kiln-rust of the native sysroot (no clash with \
oe-core's rust-native). The target's std is built from rust-src by each \
program (-Zbuild-std, kiln_cargo.bbclass): oe-core's rust 1.94.1 is a \
stable compiler and its target config knows no MIPS32r5/FP64/NaN2008."
HOMEPAGE = "https://www.rust-lang.org/"
# rustc, cargo and std: Apache-2.0 or MIT; the bundled LLVM (libLLVM.so)
# Apache-2.0 with the LLVM exception. Build tools only: nothing of this
# recipe goes into an image (the std a program links is in its own LICENSE).
LICENSE = "(Apache-2.0 | MIT) & Apache-2.0-with-LLVM-exception"
LIC_FILES_CHKSUM = "file://LICENSE-APACHE;md5=22a53954e4e0ec258dfce4391e905dac \
                    file://LICENSE-MIT;md5=8a95ea02f2dd8c2953432d0ddd7cdd91 \
                    file://COPYRIGHT;md5=11a3899825f4376896e438c8c753f8dc"

# The dist date and the rustc it carries (rustc 1.102.0-nightly 6c709eb42
# 2026-11-25, cargo 0.103.0-nightly ae8f06eb4 2026-11-21), the same as
# Kiln's kiln-rust.mk and the sources' rust-toolchain.toml. To bump: the four
# xz_hash values for rustc, cargo, rust-std (x86_64-unknown-linux-gnu) and
# rust-src from https://static.rust-lang.org/dist/DATE/channel-rust-nightly.toml,
# together with Kiln's kiln-rust.hash; the recipe file name carries the date.
KILN_RUST_DATE = "2026-11-26"
KILN_RUST_RELEASE = "1.102.0-nightly"
KILN_RUST_HOST = "x86_64-unknown-linux-gnu"

# Nightly file names carry no version: the date goes into the name in
# DL_DIR and the source mirror (downloadfilename), so two nightlies never
# share a file there.
KILN_RUST_DIST = "https://static.rust-lang.org/dist/${KILN_RUST_DATE}"
SRC_URI = "\
    ${KILN_RUST_DIST}/rustc-nightly-${KILN_RUST_HOST}.tar.xz;name=rustc;downloadfilename=rustc-nightly-${KILN_RUST_DATE}-${KILN_RUST_HOST}.tar.xz \
    ${KILN_RUST_DIST}/cargo-nightly-${KILN_RUST_HOST}.tar.xz;name=cargo;downloadfilename=cargo-nightly-${KILN_RUST_DATE}-${KILN_RUST_HOST}.tar.xz \
    ${KILN_RUST_DIST}/rust-std-nightly-${KILN_RUST_HOST}.tar.xz;name=std;downloadfilename=rust-std-nightly-${KILN_RUST_DATE}-${KILN_RUST_HOST}.tar.xz \
    ${KILN_RUST_DIST}/rust-src-nightly.tar.xz;name=src;downloadfilename=rust-src-nightly-${KILN_RUST_DATE}.tar.xz \
"
# Kiln's kiln-rust.hash (from the channel manifest and the .sha256 files)
SRC_URI[rustc.sha256sum] = "da3f210ee0abb038bb0e6aa86fff703c437cd80d40746975156d204d942fbc3a"
SRC_URI[cargo.sha256sum] = "5665b7bd28d7ce0593db66c8aebc6f6d75a89e08c61f1afcc6d5f014b5c2b44c"
SRC_URI[std.sha256sum] = "021d140bba95bce4a7ac2e6207b88a30936005e6a5f2bea6261a1acad6650cae"
SRC_URI[src.sha256sum] = "d73a9c8439409e7c30f61ae37ad62083c2338d6f4862cf24379dda066893a231"

S = "${UNPACKDIR}/rustc-nightly-${KILN_RUST_HOST}"

# Prebuilt x86_64 binaries
COMPATIBLE_HOST = "x86_64.*-linux"

# libLLVM.so needs libz.so.1: zlib-native's, found through an rpath to the
# native sysroot's libdir (uninative's loader doesn't search the host's)
DEPENDS = "zlib-native patchelf-native"

inherit native

do_configure[noexec] = "1"
do_compile[noexec] = "1"

KILN_RUST_COMPONENTS = "rustc-nightly-${KILN_RUST_HOST} cargo-nightly-${KILN_RUST_HOST} \
                        rust-std-nightly-${KILN_RUST_HOST} rust-src-nightly"

# What Rust's install.sh does, without its manifest and log files (they
# would hold ${D} paths): each component's tree copied into the prefix
do_install() {
	p=${D}${libdir}/kiln-rust
	install -d $p
	for t in ${KILN_RUST_COMPONENTS}; do
		for c in $(cat ${UNPACKDIR}/$t/components); do
			cp -R --no-preserve=ownership ${UNPACKDIR}/$t/$c/. $p/
		done
	done
	rm -f $p/manifest.in
	rm -rf $p/share $p/etc/bash_completion.d
	for l in $p/lib/libLLVM.so.*; do
		patchelf --add-rpath '$ORIGIN/..' $l
	done
	# The pin: this rustc, and the crates std needs for -Zbuild-std
	$p/bin/rustc -vV | grep -qx 'release: ${KILN_RUST_RELEASE}' || \
		bbfatal "rustc is not ${KILN_RUST_RELEASE}: $($p/bin/rustc -vV | grep ^release)"
	test -d $p/lib/rustlib/src/rust/library/vendor || \
		bbfatal "rust-src has no library/vendor (-Zbuild-std needs it offline)"
}

# Rust's dist binaries as Rust built them (the same bytes as the Buildroot
# toolchain, apart from libLLVM's rpath above): not stripped again
INHIBIT_SYSROOT_STRIP = "1"
