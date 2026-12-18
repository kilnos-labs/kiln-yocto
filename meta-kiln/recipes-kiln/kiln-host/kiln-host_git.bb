SUMMARY = "kiln-host, the Rust Klipper host, and kiln-agent, the root update agent's loop in Rust"
DESCRIPTION = "/usr/bin/kiln-host (used only with /data/ad5x/kiln-host.enable, \
docs/kiln-host.md) and /usr/bin/kiln-agent (used by S68ad5x-update-agent only \
with /data/ad5x/kiln-agent.enable, docs/kiln-agent.md), built from their \
public source with the pinned Rust nightly, as Kiln's Buildroot packages \
kiln-host and kiln-agent build them."
HOMEPAGE = "https://github.com/djvalic/kiln-host"

# kiln-host: GPL-3.0; it ports parts of Jinja2 (BSD-3-Clause, rust/kiln-template)
# and CPython (PSF-2.0, rust/kiln-py) (THIRD-PARTY.md). Linked in from crates.io
# (rust/Cargo.lock, licences from each crate's manifest): adler2, cfg-if,
# crc32fast, equivalent, flate2, hashbrown, indexmap, itoa, libc, serde_core,
# serde_json (MIT or Apache-2.0 choices), memchr (Unlicense or MIT),
# miniz_oxide (MIT or Zlib or Apache-2.0), foldhash (Zlib), simd-adler32 and
# zmij (MIT); and std, built from rust-src: MIT or Apache-2.0, its
# compiler-builtins MIT and Apache-2.0 with the LLVM exception.
LICENSE = "GPL-3.0-only & BSD-3-Clause & PSF-2.0 & (MIT | Apache-2.0) & (Unlicense | MIT) & Zlib & MIT & Apache-2.0-with-LLVM-exception"
# kiln-agent links only libc, std and its crates
LICENSE:kiln-agent = "GPL-3.0-only & (MIT | Apache-2.0) & MIT & Apache-2.0-with-LLVM-exception"
LIC_FILES_CHKSUM = "file://LICENSE;md5=1ebbd3e34237af26da5dc08a4e440464 \
                    file://THIRD-PARTY.md;md5=dcd36772855f6651fbdd3819ef902c2e"

# buildroot/package/kiln-host/kiln-host.mk and kiln-agent.mk (Kiln 57cfe517):
# the same commit for both, the export of Kiln OS's bleeding-edge 24bfc7e6.
# To update: the new commit here (both programs), then
# `bitbake -c update_crates kiln-host` for kiln-host-crates.inc.
PV = "0.1.0+git"
SRC_URI = "git://github.com/djvalic/kiln-host.git;protocol=https;branch=main"
SRCREV = "6699eb806b17da2f1eac7d2936d1d87ce09b39c2"

require ${BPN}-crates.inc

inherit kiln_cargo

# The Cargo workspace (rust/Cargo.toml, rust/Cargo.lock, rust/targets/)
KILN_CARGO_WORKSPACE = "${S}/rust"
# One cargo build per program, as the two Buildroot packages (cargo -p)
KILN_CARGO_PACKAGES = "kiln-host kiln-agent"

PACKAGES =+ "kiln-agent"
SUMMARY:kiln-agent = "kiln-agent, the root update agent's request loop in Rust"
FILES:kiln-agent = "${bindir}/kiln-agent"
