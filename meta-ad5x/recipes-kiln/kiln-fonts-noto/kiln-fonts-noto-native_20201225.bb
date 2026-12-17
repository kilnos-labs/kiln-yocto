SUMMARY = "Noto Sans Regular, Bold and Black as Kiln's builder has them (build-time only)"
DESCRIPTION = "tools/make_install_screens.py (ad5x-system: the boards' update screens) \
draws with Noto Sans from the build machine's /usr/share/fonts. Kiln's release builder \
runs Debian's fonts-noto-core and fonts-noto-extra 20201225-2: the same three files, \
checked byte for byte (sha256 below), so the screens come out from the same fonts."
HOMEPAGE = "https://packages.debian.org/source/sid/fonts-noto"
LICENSE = "OFL-1.1"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/OFL-1.1;md5=fac3a519e5e9eb96316656e0ca4f2b90"
SRC_URI = "https://deb.debian.org/debian/pool/main/f/fonts-noto/fonts-noto-core_${PV}-2_all.deb;subdir=core;name=core \
           https://deb.debian.org/debian/pool/main/f/fonts-noto/fonts-noto-extra_${PV}-2_all.deb;subdir=extra;name=extra"
SRC_URI[core.sha256sum] = "97978d09b68445fcf85342b106cd2e812d7813e3d5626f9884a5f344c3a55973"
SRC_URI[extra.sha256sum] = "c5e928c74c06dbcb9a19437413d66b40aaa9521847726b74f0e928c9daea43ef"
S = "${UNPACKDIR}"
inherit native
do_configure[noexec] = "1"
do_compile[noexec] = "1"
# Not under ${datadir}/fonts: staging.bbclass leaves that folder out of the
# sysroot (SYSROOT_DIRS_IGNORE)
do_install() {
	d=${D}${datadir}/kiln-fonts-noto
	install -d $d
	install -m 0644 ${S}/core/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf $d/
	install -m 0644 ${S}/core/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf $d/
	install -m 0644 ${S}/extra/usr/share/fonts/truetype/noto/NotoSans-Black.ttf $d/
	cd $d && printf '%s\n' \
		'89c3c497f618fdaa0b2d1e98fef93582f28c71debd2c4a8cdf41f190ced2909d  NotoSans-Regular.ttf' \
		'e83493c945848ecd4a9ad0f6d19164541a0d3e23a9c952304a00a46e00272ac5  NotoSans-Bold.ttf' \
		'1d26f3b7cd1028d6f8db489d6a049ba49da9d37deb41794ef89301fd9ce3f054  NotoSans-Black.ttf' |
		sha256sum -c --quiet
}
