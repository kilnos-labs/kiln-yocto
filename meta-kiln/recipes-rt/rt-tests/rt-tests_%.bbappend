# Buildroot's image has no bash: rt-tests' one bash script
# (determine_maximum_mpps.sh) is in that image too and can't run there
# either; cyclictest and the others are C
RDEPENDS:${PN}:remove:kiln = "bash"
INSANE_SKIP:${PN}:append:kiln = " file-rdeps"
