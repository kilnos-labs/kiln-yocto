# wpa_supplicant on the Creator 5: creator5_defconfig and
# creator5_recovery_defconfig have the AD5X's wpa_supplicant options, so
# the AD5X's whole .config (meta-ad5x files/, its bbappend's do_configure
# and do_install), the same values as :ad5x there. wpa-supplicant is a
# tune-arch recipe, shared by both machines: equal values keep one
# signature and one package for both
KILN_WPA_CONFIG:creator5 = "wpa_supplicant-ad5x${@'-recovery' if d.getVar('KILN_VARIANT') == 'recovery' else ''}.config"
DEPENDS:append:creator5 = " readline"
FILES:${PN}:append:creator5 = " ${datadir}/dbus-1/system.d/wpa_supplicant.conf"
