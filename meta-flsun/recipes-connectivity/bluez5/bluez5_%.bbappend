# As Buildroot's bluez5_utils in flsunv400_defconfig: bluetoothd,
# bluetoothctl, the tools with the older hci ones, gatttool, and btmgmt
# (gives the V400's chip its address); no profiles, no obex, no udev helper.
# One build for both printers (they share the tune), so the T1 has the
# tools too, which flsunt1_defconfig leaves out; btmgmt and gatttool are in
# bluez5-noinst-tools, the V400's only
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
PACKAGECONFIG:flsun = "readline tools deprecated"
NOINST_TOOLS_READLINE:flsun = "tools/btmgmt attrib/gatttool"
NOINST_TOOLS_BT:flsun = ""
SRC_URI:append:flsun = " file://S40bluetoothd"
# Buildroot's start script for OE's (sysvinit runlevels)
INITSCRIPT_PACKAGES:flsun = ""
do_install:append:flsun() {
	rm -f ${D}${sysconfdir}/init.d/bluetooth
	install -D -m 0755 ${UNPACKDIR}/S40bluetoothd ${D}${sysconfdir}/init.d/S40bluetoothd
	# The V400's S39kiln-bt-addr binds the pairings' folder on /data over it
	install -d ${D}${localstatedir}/lib/bluetooth
}
