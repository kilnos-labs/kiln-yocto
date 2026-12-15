# Buildroot's chrony (package/chrony/chrony.mk): privilege drop to the
# user "chrony" (Kiln's /etc/default/chronyd chowns /run/chrony to it), no
# editline/nss/gnutls/seccomp
PACKAGECONFIG = "privdrop ${@bb.utils.filter('DISTRO_FEATURES', 'ipv6', d)}"
PACKAGECONFIG[privdrop] = "--with-user=chrony,--disable-privdrop,libcap"
USERADD_PARAM:${PN} = "--system -d /run/chrony -M --shell /bin/false -g chrony chrony"
GROUPADD_PARAM:${PN} = "--system chrony"
do_install:append() {
	install -d -o chrony -g chrony ${D}${localstatedir}/lib/chrony
}
FILES:${PN} += "${localstatedir}/lib/chrony"
