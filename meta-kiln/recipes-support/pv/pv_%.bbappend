# No ptest in this distro, and no binary locales (ENABLE_BINARY_LOCALE_GENERATION
# = 0): pv's ptest dependency would fail QA (build-deps), as gawk's did
RDEPENDS:${PN}-ptest:remove:kiln = "glibc-binary-localedata-c"
