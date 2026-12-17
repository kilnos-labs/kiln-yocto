# Kiln's Rust programs (kiln-host, kiln-agent, kiln-metadata), built as
# Kiln's Buildroot builds them (buildroot/package/pkg-kiln-cargo.mk):
#  - the pinned nightly kiln-rust-native, not oe-core's rust (a stable 1.94.1
#    whose target config has no MIPS32r5/FP64/NaN2008);
#  - Kiln's own target spec from the program's source (mipsel-kiln-linux-gnu:
#    cpu mips32r5, +mips32r5,+fp64,+nan2008,+abs2008,+nomadd4, o32);
#  - std built from rust-src for that target: -Zbuild-std=std,panic_abort
#    -Zbuild-std-features= -Zjson-target-spec;
#  - the workspace's own release profile (fat LTO, one codegen unit, panic
#    abort, trim-paths), except its strip (KILN_CARGO_STRIP below); no
#    other CARGO_PROFILE_* and no RUSTFLAGS from here.
#
# Crates: crate:// URIs in the recipe (<recipe>-crates.inc, made from the
# source's Cargo.lock; `bitbake -c update_crates <recipe>` makes it again).
# bitbake fetches and checksums them, so DL_DIR and the source mirror hold
# them and the build runs offline (--frozen). std's own crates come from
# rust-src (library/vendor).
#
# A recipe sets SRC_URI/SRCREV, LICENSE, and:
#   KILN_CARGO_WORKSPACE    folder with the workspace's Cargo.toml and
#                           Cargo.lock (default ${S})
#   KILN_CARGO_PACKAGES     workspace packages, one `cargo build -p` each
#                           (as Buildroot: one package per build, so no
#                           feature unification between them)
#   KILN_CARGO_BINS         binaries to install into ${bindir}: NAME or
#                           NAME:INSTALLED_NAME
#   KILN_CARGO_TARGET_SPEC  the target spec (default: the source's own copy,
#                           targets/<target>.json in the workspace, as
#                           Buildroot's <PKG>_CARGO_TARGET_SPEC)
#   KILN_CARGO_BUILD_OPTS   extra cargo build options

# Kiln's Rust target for this tune. Only the X2600's ABI has one (Buildroot:
# kiln-rust/Config.in.host, BR2_PACKAGE_HOST_KILN_RUST_ARCH_SUPPORTS); a
# recipe using this class is skipped elsewhere. aarch64 would be Rust's
# built-in aarch64-unknown-linux-gnu (no spec file), not turned on in
# Buildroot either until the programs' tests have run there.
def kiln_rust_target(d):
    tf = (d.getVar('TUNE_FEATURES') or '').split()
    if d.getVar('TARGET_ARCH') == 'mipsel' and d.getVar('TCLIBC') == 'glibc' \
            and all(f in tf for f in ('o32', 'mips32r5', 'fp64', 'nan2008')):
        return 'mipsel-kiln-linux-gnu'
    return ''

KILN_RUST_TARGET ?= "${@kiln_rust_target(d)}"
# What every binary must say (readelf), checked after the build: Buildroot's
# kiln-host, kiln-metadata and kiln-agent have e_flags 0x70001407
# (noreorder, pic, cpic, nan2008, o32), ISA MIPS32r5, FP ABI "Hard float
# (32-bit CPU, 64-bit FPU)" (package/kiln-rust-bin/files, Kiln 78cf80d5)
KILN_RUST_ELF_FLAGS ?= "${@'0x70001407' if d.getVar('KILN_RUST_TARGET') == 'mipsel-kiln-linux-gnu' else ''}"

python () {
    if not d.getVar('KILN_RUST_TARGET'):
        raise bb.parse.SkipRecipe("Kiln's Rust target exists only for the X2600 tune "
                                  "(mipsel, o32, mips32r5, fp64, nan2008, glibc)")
}

DEPENDS:append = " kiln-rust-native"

# `bitbake -c update_crates <recipe>` writes <recipe>-crates.inc from the
# source's Cargo.lock (a task of its own, not part of the build)
inherit cargo-update-recipe-crates

KILN_RUST_PREFIX = "${STAGING_LIBDIR_NATIVE}/kiln-rust"
KILN_RUST_BUILD_TARGET = "${BUILD_ARCH}-unknown-linux-gnu"
# The target names in environment variable names: CARGO_TARGET_<UPPER>_LINKER
# (cargo), CC_<lower_with_underscores> (cc-rs)
KILN_RUST_TARGET_UVAR = "${@d.getVar('KILN_RUST_TARGET').upper().replace('-', '_')}"
KILN_RUST_TARGET_VAR = "${@d.getVar('KILN_RUST_TARGET').replace('-', '_')}"
KILN_RUST_BUILD_TARGET_UVAR = "${@d.getVar('KILN_RUST_BUILD_TARGET').upper().replace('-', '_')}"

KILN_CARGO_WORKSPACE ?= "${S}"
KILN_CARGO_PACKAGES ?= "${BPN}"
KILN_CARGO_BINS ?= "${KILN_CARGO_PACKAGES}"
KILN_CARGO_TARGET_SPEC ?= "${KILN_CARGO_WORKSPACE}/targets/${KILN_RUST_TARGET}.json"
KILN_CARGO_BUILD_OPTS ?= ""

# Builds in the workspace (target/ there, as Buildroot and rust/build.sh):
# with trim-paths cargo writes the workspace's paths relative, so nothing of
# ${WORKDIR} reaches the binaries
B = "${KILN_CARGO_WORKSPACE}"

# The crate fetcher unpacks crates into ${UNPACKDIR}/cargo_home/bitbake
export CARGO_HOME = "${UNPACKDIR}/cargo_home"
# The crates as a directory source under CARGO_HOME/registry/src (Kiln's
# kiln-cargo-vendor-registry): with trim-paths cargo writes a crates.io
# crate's panic paths as /cargo/registry/... only from there, as a registry
# build does (from elsewhere /cargo/deps/..., other .rodata bytes)
KILN_CARGO_VENDOR = "${CARGO_HOME}/registry/src/kiln-vendor"
KILN_RUST_STD_VENDOR = "${KILN_RUST_PREFIX}/lib/rustlib/src/rust/library/vendor"

KILN_CARGO_WRAPPERS = "${WORKDIR}/kiln-cargo-bin"

# Single programs for cargo and cc-rs (they take no arguments with the
# path). The target C compiler without CFLAGS, as Buildroot's TARGET_CC (its
# toolchain wrapper: arch flags and sysroot): here ${CC} = the cross gcc,
# TUNE_CCARGS and --sysroot, plus DEBUG_PREFIX_MAP (kiln-chelper's build.rs
# compiles Klipper's chelper with its own "-g" and no CFLAGS: without the
# map its DWARF, now kept in the -dbg package, would hold TMPDIR paths and
# fail QA buildpaths; debug paths only, the code is the same). The linker with LDFLAGS (GNU hash, as-needed,
# relro: what OE's own Rust classes pass and the ldflags QA expects).
# kiln-reactor's and kiln-metadata's build.rs call
# mipsel-buildroot-linux-gnu-gcc/-ar by name: those names point at the same
# wrappers.
kiln_cargo_wrapper() {
	printf '#!/bin/sh\nexec %s "$@"\n' "$2" > ${KILN_CARGO_WRAPPERS}/$1
	chmod 0755 ${KILN_CARGO_WRAPPERS}/$1
}

kiln_cargo_wrappers() {
	rm -rf ${KILN_CARGO_WRAPPERS}
	install -d ${KILN_CARGO_WRAPPERS}
	kiln_cargo_wrapper target-cc "${CC} ${DEBUG_PREFIX_MAP}"
	kiln_cargo_wrapper target-cxx "${CXX}"
	kiln_cargo_wrapper target-ar "${AR}"
	kiln_cargo_wrapper target-ccld "${CCLD} ${LDFLAGS}"
	kiln_cargo_wrapper build-cc "${BUILD_CC}"
	kiln_cargo_wrapper build-cxx "${BUILD_CXX}"
	kiln_cargo_wrapper build-ccld "${BUILD_CCLD} ${BUILD_LDFLAGS}"
	if [ "${KILN_RUST_TARGET}" = mipsel-kiln-linux-gnu ]; then
		ln -s target-cc ${KILN_CARGO_WRAPPERS}/mipsel-buildroot-linux-gnu-gcc
		ln -s target-ar ${KILN_CARGO_WRAPPERS}/mipsel-buildroot-linux-gnu-ar
	fi
}

kiln_cargo_do_configure() {
	kiln_cargo_wrappers
	# a clean build each time (no target/ from an earlier run)
	rm -rf ${KILN_CARGO_WORKSPACE}/target
	[ -f ${KILN_CARGO_WORKSPACE}/Cargo.lock ] || bbfatal "no Cargo.lock in ${KILN_CARGO_WORKSPACE}"
	[ -f ${KILN_CARGO_TARGET_SPEC} ] || bbfatal "no target spec ${KILN_CARGO_TARGET_SPEC}"
	[ -d ${KILN_RUST_STD_VENDOR} ] || bbfatal "${KILN_RUST_STD_VENDOR} missing (kiln-rust-native)"
	# The program's crates first, then std's; a std crate with the same
	# NAME-VERSION is the same crates.io file and is skipped (cargo refuses
	# two copies of one package in a directory source)
	rm -rf ${KILN_CARGO_VENDOR}
	install -d ${KILN_CARGO_VENDOR}
	for c in ${CARGO_HOME}/bitbake/*/ ${KILN_RUST_STD_VENDOR}/*/; do
		c=${c%/}
		[ -f $c/Cargo.toml ] || continue
		[ -e ${KILN_CARGO_VENDOR}/${c##*/} ] && continue
		ln -s $c ${KILN_CARGO_VENDOR}/${c##*/}
	done
	cat > ${CARGO_HOME}/config.toml <<-EOF
	[source.crates-io]
	replace-with = "kiln-vendor"

	[source.kiln-vendor]
	directory = "${KILN_CARGO_VENDOR}"

	[net]
	offline = true

	[term]
	progress.when = "never"
	EOF
}

# The environment of every cargo build (Buildroot's KILN_CARGO_ENV): our
# cargo and rustc by full path, nothing from a user's rustup, no
# RUSTFLAGS; cc-rs gets the target tools through the per-target variables
# and the build machine's through HOST_*, so neither leaks into the other.
kiln_cargo_env() {
	unset CC CXX CPP LD AR CFLAGS CXXFLAGS CPPFLAGS LDFLAGS RUSTFLAGS CARGO_ENCODED_RUSTFLAGS \
		RUSTC_WRAPPER CARGO_BUILD_RUSTC_WRAPPER RUSTUP_TOOLCHAIN CARGO_BUILD_TARGET
	export PATH="${KILN_CARGO_WRAPPERS}:${KILN_RUST_PREFIX}/bin:$PATH"
	export CARGO="${KILN_RUST_PREFIX}/bin/cargo"
	export RUSTC="${KILN_RUST_PREFIX}/bin/rustc"
	export CARGO_INCREMENTAL=0
	if [ -n "${KILN_CARGO_STRIP}" ]; then
		export CARGO_PROFILE_RELEASE_STRIP="${KILN_CARGO_STRIP}"
	fi
	export CARGO_TARGET_${KILN_RUST_TARGET_UVAR}_LINKER="${KILN_CARGO_WRAPPERS}/target-ccld"
	export CARGO_TARGET_${KILN_RUST_BUILD_TARGET_UVAR}_LINKER="${KILN_CARGO_WRAPPERS}/build-ccld"
	export CC_${KILN_RUST_TARGET_VAR}="${KILN_CARGO_WRAPPERS}/target-cc"
	export CXX_${KILN_RUST_TARGET_VAR}="${KILN_CARGO_WRAPPERS}/target-cxx"
	export AR_${KILN_RUST_TARGET_VAR}="${KILN_CARGO_WRAPPERS}/target-ar"
	export CFLAGS_${KILN_RUST_TARGET_VAR}="${CFLAGS}"
	export CXXFLAGS_${KILN_RUST_TARGET_VAR}="${CXXFLAGS}"
	export HOST_CC="${KILN_CARGO_WRAPPERS}/build-cc"
	export HOST_CXX="${KILN_CARGO_WRAPPERS}/build-cxx"
	export HOST_CFLAGS="${BUILD_CFLAGS}"
	export HOST_CXXFLAGS="${BUILD_CXXFLAGS}"
	export PKG_CONFIG_ALLOW_CROSS=1
}

kiln_cargo_do_compile() {
	(
	kiln_cargo_env
	cd ${KILN_CARGO_WORKSPACE}
	for p in ${KILN_CARGO_PACKAGES}; do
		bbnote "cargo build -p $p (${KILN_RUST_TARGET})"
		$CARGO build -v --frozen --release \
			${@oe.utils.parallel_make_argument(d, '-j %d')} \
			--manifest-path Cargo.toml -p $p \
			-Zbuild-std=std,panic_abort -Zbuild-std-features= -Zjson-target-spec \
			--target ${KILN_CARGO_TARGET_SPEC} \
			${KILN_CARGO_BUILD_OPTS}
	done
	)
	for b in ${KILN_CARGO_BINS}; do
		kiln_cargo_check_elf ${KILN_CARGO_OUT}/${b%%:*}
	done
}
KILN_CARGO_OUT = "${KILN_CARGO_WORKSPACE}/target/${KILN_RUST_TARGET}/release"

# The X2600 ABI of a built binary (as scripts/x2600-check.sh reads it)
kiln_cargo_check_elf() {
	[ -f $1 ] || bbfatal "$1 was not built"
	[ -n "${KILN_RUST_ELF_FLAGS}" ] || return 0
	h=$(${READELF} -h $1)
	a=$(${READELF} -A $1)
	echo "$h" | grep -q "Flags: *${KILN_RUST_ELF_FLAGS}," || \
		bbfatal "$1: e_flags $(echo "$h" | sed -n 's/^ *Flags: *//p'), want ${KILN_RUST_ELF_FLAGS}"
	echo "$a" | grep -q '^ISA: MIPS32r5$' || bbfatal "$1: not MIPS32r5: $(echo "$a" | grep ^ISA)"
	echo "$a" | grep -q '^FP ABI: Hard float (32-bit CPU, 64-bit FPU)$' || \
		bbfatal "$1: FP ABI: $(echo "$a" | grep '^FP ABI')"
	bbnote "$1: $(echo "$h" | sed -n 's/^ *Flags: *//p')"
}

# Copied from target/, not `cargo install` (that would build again)
kiln_cargo_do_install() {
	for b in ${KILN_CARGO_BINS}; do
		install -D -m 0755 ${KILN_CARGO_OUT}/${b%%:*} ${D}${bindir}/${b##*:}
	done
}

EXPORT_FUNCTIONS do_configure do_compile do_install

# Stripping: the workspace's release profile strips (strip = true). Here
# cargo doesn't (Cargo's config profile overrides the manifest's; nothing
# else of the profile changes), and OE strips as Buildroot strips the
# installed copy (strip --remove-section=.comment --remove-section=.note:
# oe.package.runstrip; Buildroot's STRIPCMD, package/Makefile.in), so the image gets the
# same size as Kiln's and the symbols and the C parts' DWARF go to the -dbg
# packages. To ship cargo's stripped file instead: KILN_CARGO_STRIP = "" and
# INSANE_SKIP:<package> += "already-stripped" for each package with a binary
# (that QA reads only INSANE_SKIP:<package>, oe/package.py).
KILN_CARGO_STRIP ?= "none"
# The libc crate calls glibc's 32-bit time functions on 32-bit targets (as
# oe-core's cargo_common.bbclass says, rust-lang/libc#3223); the same in
# the Buildroot binaries.
INSANE_SKIP:append = " 32bit-time"
