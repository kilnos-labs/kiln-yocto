SUMMARY = "HelixScreen touch screen UI with Kiln OS's patches (package/helixscreen)"
DESCRIPTION = "Upstream's build for the printer's SoC as Kiln's helixscreen.mk runs it: \
dynamic against the image's glibc, the tune's ISA flags, the packaging build (no mocks, no \
remote control, no diagnostic uploads), DRM with fbdev beside it, no libinput; \
installed under /usr/lib/helixscreen with helixscreen.mk's trims."
HOMEPAGE = "https://github.com/prestonbrown/helixscreen"
# As helixscreen.mk (HELIXSCREEN_LICENSE). The vendored libraries linked into
# helix-screen (LVGL, libhv, spdlog/fmt, libnl, wpa_supplicant's client, Lua,
# ...) are not listed there either: an open item for both builds
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=1ebbd3e34237af26da5dc08a4e440464"

# HELIXSCREEN_VERSION / HELIXSCREEN_COMMIT (the tag's commit), with the
# submodules the superproject pins
HELIXSCREEN_VERSION = "v1.2.0-beta.1"
PV = "1.2.0~beta.1"
SRCREV = "8d81c725831507aa4f5c40be29a9a5343d570d82"
# (alpha.12's new lib/libyuv submodule comes with gitsm: only Android's
# build and the tests compile it, not the printers' targets)
SRC_URI = "gitsm://github.com/prestonbrown/helixscreen.git;protocol=https;nobranch=1"
S = "${UNPACKDIR}/${BP}"

inherit python3native pkgconfig

# What this recipe needs from the layers above core; without either one it
# is skipped (docs/printer-interface.md, "HelixScreen"):
# - HELIX_PLATFORM, from the SoC layer's bbappend: upstream's PLATFORM_TARGET
#   (mk/cross.mk), which picks the sources and the build folder. Upstream's
#   compiler flags for it are not used: HELIX_CFLAGS below replaces them
# - HELIX_PRINTER_IMAGES and HELIX_UNIT_IMAGES, from the printer's bbappend:
#   the pictures kept (find -name patterns; "none": no filament unit)
python () {
    for v, who in (('HELIX_PLATFORM', 'SoC'), ('HELIX_PRINTER_IMAGES', 'printer'), ('HELIX_UNIT_IMAGES', 'printer')):
        if not d.getVar(v):
            raise bb.parse.SkipRecipe('%s not set: the %s layer has no helixscreen bbappend' % (v, who))
}

# Kiln's patches as Buildroot applies them, not through OE's patch step:
# OE (quilt or patch) keeps its copies and series in ${S}/patches, which is
# HelixScreen's own folder of submodule patches; mk/patches.mk then finds
# Kiln's files there with no apply block and refuses to build. Buildroot:
# 1. HELIXSCREEN_GIT_INIT (post-extract): lib/lvgl, lib/libhv, lib/lua,
#    lib/libnl and the top folder made fresh git trees (upstream's own
#    patches go in with `git -C <submodule> apply` at build time)
# 2. its patch step: BR2_GLOBAL_PATCH_DIR's folders in order (patches/shared,
#    then patches/<printer>), each folder's *.patch sorted, by
#    support/scripts/apply-patches.sh (patch -F0 -g0 -p1 -E -t -N
#    --no-backup-if-mismatch; any .rej fails)
# Then the patches in SRC_URI, in its order, the same way: a printer layer's
# own files.
#
# A printer adds patches in its bbappend, both kinds after the shared ones:
#   KILN_HELIX_PATCH_DIRS:<machine> = "shared <printer>"
#       kiln-os's buildroot/patches/<printer>/helixscreen
#   FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
#   SRC_URI:append:<machine> = " file://0001-....patch"
#       files in the printer's layer, as for any recipe
KILN_HELIX_PATCH_DIRS ?= "shared"
def kiln_helix_patches(d):
    import glob, os
    src = d.getVar('KILN_SRC') or ''
    out = []
    for sub in (d.getVar('KILN_HELIX_PATCH_DIRS') or '').split():
        out += sorted(glob.glob(os.path.join(src, 'buildroot/patches', sub, 'helixscreen', '*.patch')))
    return ' '.join(out)
KILN_HELIX_PATCHES = "${@kiln_helix_patches(d)}"

def kiln_helix_layer_patches(d):
    out = []
    for p in src_patches(d):
        _, _, local, _, _, parm = bb.fetch.decodeurl(p)
        if parm.get('striplevel', '1') != '1' or parm.get('patchdir'):
            bb.fatal('helixscreen: %s: only -p1 patches against the top folder (no striplevel, no patchdir)' % local)
        out.append(local)
    return ' '.join(out)
KILN_HELIX_LAYER_PATCHES = "${@kiln_helix_layer_patches(d)}"

# OE's own patch step applies nothing (above); its QA of SRC_URI's patches
# (Upstream-Status) still runs after it
python do_patch() {
    bb.note('SRC_URI patches are applied by do_kiln_helix_patch')
}

# gc.auto=0, maintenance.auto=false: the commit starts no detached auto-gc,
# which packed and deleted the loose objects while do_compile copied ${S}.
# Each folder's own .git goes first (a git tree an earlier run made there:
# `git commit` then has nothing to commit and fails)
do_kiln_helix_git_init() {
	cd ${S}
	rm -rf .git
	find . -name .git -type f -delete
	for d in lib/lvgl lib/libhv lib/lua lib/libnl .; do
		(cd ${S}/$d && rm -rf .git && git init -q && git add -A . &&
		 git -c user.name=buildroot -c user.email=buildroot@localhost \
			-c gc.auto=0 -c maintenance.auto=false \
			commit -q --no-verify -m import) || bbfatal "git init in $d failed"
	done
}
addtask kiln_helix_git_init after do_unpack before do_patch

do_kiln_helix_patch() {
	for p in ${KILN_HELIX_PATCHES} ${KILN_HELIX_LAYER_PATCHES}; do
		bbnote "Applying $p"
		patch -F0 -g0 -p1 -E --no-backup-if-mismatch -d ${S} -t -N < $p ||
			bbfatal "patch $p failed"
	done
	if [ -n "$(find ${S} -name '*.rej' -print -quit)" ]; then
		bbfatal "Kiln's HelixScreen patches left .rej files"
	fi
}
do_kiln_helix_patch[file-checksums] = "${@' '.join(p + ':True' for p in d.getVar('KILN_HELIX_PATCHES').split())}"
# A changed patch set unpacks a fresh tree first (as patches in SRC_URI do
# through do_fetch): patching runs on the tree it was written for, never on
# one an earlier set already patched ("would create the file ..., which
# already exists" and failed hunks after a Kiln change). SRC_URI's patches
# do the same through do_fetch
do_unpack[file-checksums] += "${@' '.join(p + ':True' for p in d.getVar('KILN_HELIX_PATCHES').split())}"
# The same for a changed git-init or patch step: both run once, on the tree
# do_unpack made (a re-run on a git-initialised, patched tree fails)
do_unpack[vardeps] += "do_kiln_helix_git_init do_kiln_helix_patch"
addtask kiln_helix_patch after do_patch before do_configure
# In the release's source archive too (kiln-legal.bbclass): the whole list in
# the order applied (OE's own series there has only SRC_URI's)
KILN_LEGAL_EXTRA_PATCHES = "${KILN_HELIX_PATCHES} ${KILN_HELIX_LAYER_PATCHES}"

# helixscreen.mk's HELIXSCREEN_DEPENDENCIES (host-pkgconf: pkgconfig.bbclass)
DEPENDS = "openssl zlib libdrm python3-pyyaml-native autoconf-native automake-native \
	libtool-native bison-native flex-native coreutils-native"
# Host tools the Makefile calls that OE's HOSTTOOLS leaves out: cksum (the
# patch stamps in mk/patches.mk), from coreutils-native. git (its own
# submodule patches), nproc, find, sed, tar are HOSTTOOLS

def kiln_helix_define(prefix, name):
    return prefix + (name or '').upper().replace('-', '_')
HELIX_PRINTER_DEFINE = "${@kiln_helix_define('HELIX_KILN_', d.getVar('KILN_PRINTER'))}"
# Upstream's platform key at run time (src/platform/platform_table.cpp)
HELIX_PLATFORM_DEFINE = "${@kiln_helix_define('HELIX_PLATFORM_', d.getVar('HELIX_PLATFORM'))}"
# The CPU's flags: the compiler wrappers below pass the tune's (HOST_CC_ARCH
# has TUNE_CCARGS), so a SoC layer only sets this to repeat some
HELIX_CPU_CFLAGS ?= ""
# HELIXSCREEN_CFLAGS, plus OE's prefix maps (no build paths in the binary's
# debug info and __FILE__ strings)
HELIX_CFLAGS = "${HELIX_CPU_CFLAGS} \
	-D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64 \
	-Os -flto=auto -ffunction-sections -fdata-sections \
	-fno-omit-frame-pointer -funwind-tables -fmerge-all-constants -fno-ident \
	-Wno-error=conversion -Wno-error=sign-conversion \
	-DHELIX_RELEASE_BUILD -D${HELIX_PLATFORM_DEFINE} -DHELIX_KILN -D${HELIX_PRINTER_DEFINE} \
	-I${STAGING_INCDIR}/libdrm -DHELIX_NO_LIBINPUT ${DEBUG_PREFIX_MAP}"
HELIX_LDFLAGS = "-Wl,--gc-sections -Wl,-O2 -Wl,--as-needed -flto=auto"
# One line, single spaces: the Makefile writes each compile command into a
# JSON fragment (.ccj) as is, and the tabs of the continuation lines above
# are control characters JSON refuses (the compile_commands.json merge after
# the build then fails: every fragment unreadable). Buildroot's make
# variables have no tabs; this keeps the same merge step running
HELIX_CFLAGS_ARG = "${@' '.join(d.getVar('HELIX_CFLAGS').split())}"
# OE's LDFLAGS first (hash style, relro/now, the prefix maps: QA ldflags),
# then Buildroot's TARGET_LDFLAGS for HelixScreen as helixscreen.mk passes
# them. The Makefile adds TARGET_LDFLAGS to every program it links (also
# helix-splash and helix-watchdog, which the image doesn't install); libnl is
# built static with its own LDFLAGS= and links no program
HELIX_LDFLAGS_ARG = "${@' '.join((d.getVar('LDFLAGS') + ' ' + d.getVar('HELIX_LDFLAGS')).split())}"

# HELIXSCREEN_MAKE_OPTS. TARGET_ARCH only names the target in the build's log
EXTRA_OEMAKE = " \
	PLATFORM_TARGET=${HELIX_PLATFORM} \
	CROSS_COMPILE=${TARGET_PREFIX} \
	TARGET_TRIPLE=${TARGET_SYS} \
	TARGET_ARCH=${TUNE_ARCH} \
	'TARGET_CFLAGS=${HELIX_CFLAGS_ARG}' \
	'TARGET_LDFLAGS=${HELIX_LDFLAGS_ARG}' \
	STRIP_BINARY=no \
	HELIX_PACKAGING=1 \
	ENABLE_DIAGNOSTIC_UPLOADS=no \
	ENABLE_REMOTE_CONTROL=no \
	ENABLE_MOCKS=no \
	ENABLE_SDL=no ENABLE_GLES_3D=no ENABLE_OPENGLES=no \
	DISPLAY_BACKEND=drm SNAPMAKER_SKIP_LIBINPUT=yes \
	HELIX_GIT_HASH=${@d.getVar('SRCREV')[:8]} \
	SPDLOG_SYSTEM_HEADER_PATHS= \
	SKIP_OPTIONAL_DEPS=1 \
	NO_COLOR=1 \
	CCACHE= \
	PYTHON=python3 \
"

# Each compile starts from a fresh copy of the patched source in B: the
# Makefile builds in its tree (build/<platform> with the objects and the
# .patches-applied stamps, upstream's patches applied into the submodules'
# git trees, libnl's configure and objects) and relinks nothing when only
# flags change. Buildroot gets the same from a fresh extract per build.
# S stays as do_patch left it (Kiln's patches, the git trees), never built in
B = "${WORKDIR}/build-tree"
# S built in by rounds before this layout: unpacked again, into a clean S
# (KILN_HELIX_LAYOUT is in do_unpack's signature; bump it when S's handling
# changes again)
KILN_HELIX_LAYOUT = "s-pristine-b-copy"
do_unpack[vardeps] += "KILN_HELIX_LAYOUT"
do_unpack[cleandirs] += "${S}"
do_configure[noexec] = "1"
do_compile[cleandirs] = "${B}"

do_compile() {
	cp -a ${S}/. ${B}/
	# libnl's configure with OE's autotools: the Makefile's own autogen.sh
	# call puts the build machine's /usr/bin first in PATH (mk/deps.mk
	# libnl-build) and only runs when lib/libnl has no configure yet
	(cd ${B}/lib/libnl && ./autogen.sh)
	[ -x ${B}/lib/libnl/configure ] || bbfatal "libnl: autogen.sh made no configure"
	# The Makefile calls $(CROSS_COMPILE)gcc itself, as Buildroot's
	# toolchain wrapper allows: these wrappers carry OE's sysroot and tune
	# (OE's CC does, the bare ${TARGET_PREFIX}gcc doesn't)
	w=${WORKDIR}/helix-cross
	rm -rf $w && mkdir -p $w
	for t in gcc g++ cpp; do
		real=$(command -v ${TARGET_PREFIX}$t)
		printf '#!/bin/sh\nexec %s %s "$@"\n' "$real" "${HOST_CC_ARCH}${TOOLCHAIN_OPTIONS}" > $w/${TARGET_PREFIX}$t
		chmod 0755 $w/${TARGET_PREFIX}$t
	done
	# Buildroot runs it with TARGET_MAKE_ENV and, as helixscreen.mk since
	# 1.2.0-beta.1, the build host's CC and CXX in the environment: no
	# CFLAGS from the environment (the Makefile and its submodule builds set
	# their own). With no CC/CXX there, beta.1's Makefile takes clang/clang++
	# wherever the build host has them and adds clang-only flags the MIPS
	# g++ refuses; mk/cross.mk's own assignments of the cross compilers
	# ($(CROSS_COMPILE)gcc/g++, the wrappers below) still win over these
	(
		unset CC CXX CPP CFLAGS CXXFLAGS CPPFLAGS LDFLAGS
		export CC="${BUILD_CC}" CXX="${BUILD_CXX}"
		export PATH=$w:$PATH
		oe_runmake -C ${B}
	)
}

H = "${D}/usr/lib/helixscreen"
# HELIXSCREEN_INSTALL_TARGET_CMDS, step by step (comments there)
do_install() {
	install -D -m 0755 ${B}/build/${HELIX_PLATFORM}/bin/helix-screen ${H}/bin/helix-screen
	cp -R --no-preserve=ownership ${B}/ui_xml ${B}/config ${H}/
	find ${H}/ui_xml \( -name '*.c' -o -name '*.h' \) -delete
	rm -f ${H}/ui_xml/glyphs_panel.xml
	(cd ${B} && python3 scripts/minify_xml_tree.py ${H}/ui_xml)
	for f in '*.service' '*.path' '*.pkla' '*.rules' '*.init' '*k2*' '*qidi*' ensure-polkit-rule.sh \
			refresh-service-units.sh settings.json settings-test.json 'helixconfig*.json'; do
		rm -f ${H}/config/$f
	done
	install -d ${H}/assets
	cp -R --no-preserve=ownership ${B}/assets/config ${B}/assets/fonts ${B}/assets/images \
		${B}/assets/sounds ${B}/assets/zoneinfo ${B}/assets/filaments.json ${H}/assets/
	find ${H}/assets/fonts \( -name '*.c' -o -name '*.ttf' -o -name '*.otf' -o -name '.clang-format' \) -delete
	find ${H}/assets -name '*.icns' -delete
	rm -f "${H}/assets/images/orcaslicer test cube.PNG"
	find ${H}/assets/images/printers -maxdepth 1 -name '*.png' \
		! -name '${HELIX_PRINTER_IMAGES}' ! -name 'generic-corexy*' -delete
	find ${H}/assets/images/units -mindepth 1 -maxdepth 1 \
		! -name '${HELIX_UNIT_IMAGES}' -exec rm -rf {} +
	rm -rf ${H}/assets/fonts/cjk
	# The compact language packs (since 1.2.0-alpha.12; the XML is only
	# their source): the key table and Russian; English needs no pack
	find ${H}/ui_xml/translations \( -name '*.xml' -o \( -name '*.hxtr' ! -name _keys.hxtr ! -name ru.hxtr ! -name _keys.ru.hxtr \) \) -delete
	test -f ${H}/ui_xml/translations/_keys.hxtr
	test -f ${H}/ui_xml/translations/ru.hxtr
	find ${H}/assets/images/flags -name 'flag_*' ! -name 'flag_en.*' ! -name 'flag_ru.*' -delete
	rm -f ${H}/assets/images/helixscreen-logo-3d-*.png
	install -d ${D}/usr/bin
	ln -sf ../lib/helixscreen/bin/helix-screen ${D}/usr/bin/helix-screen
	printf '{"project_name": "helixscreen", "project_owner": "prestonbrown", "version": "%s", "asset_name": "helixscreen-${HELIX_PLATFORM}.zip"}\n' \
		'${HELIXSCREEN_VERSION}' > ${H}/release_info.json
	chmod -R u=rwX,go=rX ${H}
	chmod 0755 ${H}/bin/helix-screen
}
FILES:${PN} = "/usr/lib/helixscreen /usr/bin/helix-screen"
# Built for one printer (HELIX_KILN_<printer>, its pictures)
PACKAGE_ARCH = "${MACHINE_ARCH}"
