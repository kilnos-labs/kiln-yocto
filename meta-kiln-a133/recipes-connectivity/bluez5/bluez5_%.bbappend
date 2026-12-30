# As Buildroot's bluez5_utils in flsunv400_defconfig: bluetoothd,
# bluetoothctl, the tools with the older hci ones, and btmgmt (gives the
# pad's chip its address); no profiles, no obex, no udev helper
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
PACKAGECONFIG:a133 = "readline tools deprecated"
NOINST_TOOLS_READLINE:a133 = "tools/btmgmt"
NOINST_TOOLS_BT:a133 = ""
SRC_URI:append:a133 = " file://S40bluetoothd"
# Buildroot's start script for OE's (sysvinit runlevels)
INITSCRIPT_PACKAGES:a133 = ""
do_install:append:a133() {
	rm -f ${D}${sysconfdir}/init.d/bluetooth
	install -D -m 0755 ${UNPACKDIR}/S40bluetoothd ${D}${sysconfdir}/init.d/S40bluetoothd
	# S39kiln-bt-addr binds the pairings' folder on /data over it
	install -d ${D}${localstatedir}/lib/bluetooth
}
