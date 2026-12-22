# Kiln's patches to an upstream package, buildroot/patches/<dir>/<package>/,
# as file:// URIs: KILN_PATCH_PKG names the folder (Buildroot's package
# name), KILN_PATCH_DIRS the <dir>s in apply order. The default is the
# shared one only: with ${KILN_PRINTER} in it, a recipe every machine of a
# tune shares would have another signature for each printer. A recipe that
# applies a printer's folder too (BR2_GLOBAL_PATCH_DIR's order: shared, then
# the printer's) sets it itself and is MACHINE_ARCH.
KILN_PATCH_DIRS ??= "shared"
def kiln_patch_uris(d):
    import glob, os
    src = d.getVar('KILN_SRC')
    pkg = d.getVar('KILN_PATCH_PKG')
    out = []
    for sub in (d.getVar('KILN_PATCH_DIRS') or '').split():
        for p in sorted(glob.glob(os.path.join(src, 'buildroot/patches', sub, pkg, '*.patch'))):
            out.append('file://' + p)
    return ' '.join(out)
SRC_URI += "${@kiln_patch_uris(d)}"
# Kiln's patch files carry no Upstream-Status header (Buildroot doesn't ask
# for one): a warning here, not a failed build
ERROR_QA:remove = "patch-status"
WARN_QA:append = " patch-status"
