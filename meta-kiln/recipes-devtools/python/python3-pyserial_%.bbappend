# Kiln's patch (buildroot/patches/shared/python-serial)
KILN_PATCH_PKG = "python-serial"
inherit_defer ${@'kiln-patches' if d.getVar('DISTRO') == 'kiln' else ''}
