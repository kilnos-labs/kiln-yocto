# Buildroot's /usr/lib/os-release (and its /etc/os-release link), the base
# Kiln's post-build.sh edits: it rewrites NAME and PRETTY_NAME in place and
# appends VERSION_CODENAME and AD5X_PLUGIN_API, so those lines must exist
# before it runs. Same keys as Buildroot's; ID stays "buildroot" as Kiln's
# post-build says (nothing in the Kiln tree reads it, but plugins may).
# VERSION/VERSION_ID are Buildroot's release there; here the distro version.
OS_RELEASE_FIELDS:kiln = "NAME VERSION ID VERSION_ID PRETTY_NAME"
ID:kiln = "buildroot"
VERSION:kiln = "${DISTRO_VERSION}"
PRETTY_NAME:kiln = "${DISTRO_NAME}"

do_install:append:kiln() {
	# Buildroot has no initrd-release
	rm -f ${D}${sysconfdir}/initrd-release
}
