SUMMARY = "The recovery OS's touch screen UI (recovery-ui/, package/kiln-recovery-ui)"
DESCRIPTION = "LVGL v9 on fbdev and evdev, LVGL compiled in from its pinned sources \
(package/ad5x-lvgl: 9.5.0) with the UI's own lv_conf.h, SWUpdate's progress client \
library (USE_LIBSWUPDATE)."
LICENSE = "GPL-3.0-only & OFL-1.1 & MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891 \
	file://recovery-ui/fonts/OFL-1.1.txt;md5=${KILN_RUI_OFL_MD5} \
	file://lvgl/LICENCE.txt;md5=${KILN_LVGL_LICENCE_MD5}"
inherit kiln-src
# recovery-ui/ without its laptop build output (build/, as
# KILN_RECOVERY_UI_OVERRIDE_SRCDIR_RSYNC_EXCLUSIONS); LVGL v9.5.0 by git at
# the tag's commit (nobranch: a tag, not the branch head; Buildroot takes
# GitHub's archive of the same tag)
SRC_URI = "file://recovery-ui/Makefile file://recovery-ui/lv_conf.h file://recovery-ui/src/ \
           file://recovery-ui/fonts/ file://recovery-ui/i18n/ \
           git://github.com/lvgl/lvgl.git;protocol=https;nobranch=1;destsuffix=lvgl;name=lvgl"
SRCREV_lvgl = "85aa60d18b3d5e5588d7b247abf90198f07c8a63"
SRCREV_FORMAT = "lvgl"
PV = "1.0+lvgl9.5.0"
KILN_RUI_OFL_MD5 = "7a75f82b54b8af9107d35c6d3cab23ac"
KILN_LVGL_LICENCE_MD5 = "4570b6241b4fced1d1d18eb691a0e083"
DEPENDS = "swupdate"
R_ = "${S}/recovery-ui"
do_configure[noexec] = "1"
do_compile() {
	oe_runmake -C ${R_} BACKEND=fbdev O=${B}/out LVGL_DIR=${S}/lvgl \
		CC="${CC}" CFLAGS="${CFLAGS}" LDFLAGS="${LDFLAGS}" USE_LIBSWUPDATE=1
}
do_install() {
	install -D -m 0755 ${B}/out/ad5x-recovery-ui ${D}/usr/bin/ad5x-recovery-ui
}
COMPATIBLE_MACHINE = "ffx2600"
