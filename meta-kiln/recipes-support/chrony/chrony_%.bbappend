# Buildroot's chrony (package/chrony/chrony.mk): privilege drop to the
# user "chrony" (Kiln's /etc/default/chronyd chowns /run/chrony to it), no
# editline/nss/gnutls/seccomp
PACKAGECONFIG:kiln = "privdrop ${@bb.utils.filter('DISTRO_FEATURES', 'ipv6', d)}"
PACKAGECONFIG[privdrop] = "${@'--with-user=chrony' if d.getVar('DISTRO') == 'kiln' else ''},--disable-privdrop,libcap"
USERADD_PARAM:${PN}:kiln = "--system -d /run/chrony -M --shell /bin/false -g chrony chrony"
GROUPADD_PARAM:${PN}:kiln = "--system chrony"
do_install:append:kiln() {
	install -d -o chrony -g chrony ${D}${localstatedir}/lib/chrony
}
FILES:${PN}:append:kiln = " ${localstatedir}/lib/chrony"
