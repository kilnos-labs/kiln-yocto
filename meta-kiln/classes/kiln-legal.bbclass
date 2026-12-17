# What a release's licences file needs per recipe, next to the archiver's
# files (kas/legal-info.yml; scripts/legal-info.py reads it): Buildroot's
# legal-info columns (version, licence, licence files, source site) and
# the patch check: every patch the recipe applies (src_patches) must be in
# the archive with the series the archiver wrote. One JSON file,
# ARCHIVER_OUTDIR/kiln-legal.json, deployed with the archive to
# DEPLOY_DIR_SRC/ARCH/PF/ by do_deploy_archives. Written for every recipe;
# "archived": false when the archiver leaves the recipe out (its licence,
# or covered by another recipe: gcc-source for gcc/libgcc).
# KILN_LEGAL_EXTRA_PATCHES: patches a recipe applies outside OE's patch
# step (helixscreen: Kiln's patches as Buildroot applies them), in their
# order. Copied into the archive with their own series (series.kiln) and
# listed for the patch check, as Buildroot's legal-info carries the
# BR2_GLOBAL_PATCH_DIR patches it applied.
KILN_LEGAL_EXTRA_PATCHES ??= ""

python do_kiln_legal() {
    import json, os
    outdir = d.getVar('ARCHIVER_OUTDIR')
    bb.utils.mkdirhier(outdir)
    included, reason = copyleft_should_include(d)
    pn = d.getVar('PN')
    if included and d.getVar('BPN') in ('gcc', 'libgcc') and not pn.startswith('gcc-source'):
        included, reason = False, 'covered by gcc-source'
    if included and pn.startswith('glibc-locale'):
        included, reason = False, 'no source of its own (glibc)'
    patches = []
    for p in src_patches(d):
        _, _, local, _, _, parm = bb.fetch.decodeurl(p)
        patches.append({'file': os.path.basename(local), 'strip': parm.get('striplevel', '1'),
                        'patchdir': parm.get('patchdir', '')})
    extra = (d.getVar('KILN_LEGAL_EXTRA_PATCHES') or '').split()
    if included and extra:
        import shutil
        with open(os.path.join(outdir, 'series.kiln'), 'w') as f:
            f.write('# applied after OE\'s patches (file series, if there is one), in this order, with patch -p1\n')
            for p in extra:
                shutil.copy(p, outdir)
                f.write(os.path.basename(p) + ' -p1\n')
                patches.append({'file': os.path.basename(p), 'strip': '1', 'patchdir': ''})
    sites = []
    for u in (d.getVar('SRC_URI') or '').split():
        t, host, path, _, _, parm = bb.fetch.decodeurl(u)
        if t == 'file':
            continue
        if t in ('git', 'gitsm'):
            site = '%s://%s%s' % (parm.get('protocol', 'git'), host, path)
            rev = d.getVar('SRCREV_%s' % parm['name']) if parm.get('name') else d.getVar('SRCREV')
            sites.append('%s@%s' % (site, rev or ''))
        else:
            sites.append('%s://%s%s' % (t, host, path))
    lic_files = []
    for u in (d.getVar('LIC_FILES_CHKSUM') or '').split():
        _, _, path, _, _, _ = bb.fetch.decodeurl(u)
        lic_files.append(os.path.relpath(path, d.getVar('S')) if path.startswith(d.getVar('S')) else os.path.basename(path))
    have = sorted(f for f in os.listdir(outdir) if f != 'kiln-legal.json')
    info = {
        'pn': pn, 'bpn': d.getVar('BPN'), 'pv': d.getVar('PV'), 'pr': d.getVar('PR'),
        'pf': d.getVar('PF'), 'license': d.getVar('LICENSE'),
        'license_files': lic_files, 'sites': sites, 'patches': patches,
        'archived': bool(included), 'reason': reason, 'files': have,
        'archiver_arch': d.getVar('ARCHIVER_ARCH'),
    }
    with open(os.path.join(outdir, 'kiln-legal.json'), 'w') as f:
        json.dump(info, f, indent=1, sort_keys=True)
}
do_kiln_legal[vardeps] += "LICENSE LIC_FILES_CHKSUM SRC_URI PV PR KILN_LEGAL_EXTRA_PATCHES"
do_kiln_legal[file-checksums] += "${@' '.join(p + ':True' for p in (d.getVar('KILN_LEGAL_EXTRA_PATCHES') or '').split())}"
do_kiln_legal[dirs] = "${ARCHIVER_OUTDIR}"
addtask kiln_legal after do_unpack before do_deploy_archives

# after the archive only where the archiver keeps one (an "after
# do_ar_original" in addtask would run it for every recipe)
python () {
    pn = d.getVar('PN')
    if bb.data.inherits_class('archiver', d) and d.getVarFlag('do_deploy_archives', 'depends') \
            and (':do_ar_original' in (d.getVarFlag('do_deploy_archives', 'depends') or '')):
        d.appendVarFlag('do_kiln_legal', 'depends', ' %s:do_ar_original' % pn)
}
