# A git source fetched as its one commit (the vendor kernels and U-Boot are
# several GB with their history), and its source in a release's archive.
# DL_DIR has only a tarball for such a source, no clone, and OE's archiver
# (ARCHIVER_MODE[src] = "original", kas/legal-info.yml) leaves a git source
# without a clone out, without a word. kiln_ar_shallow adds it: the files of
# the commit (the site and the commit are in kiln-legal.json), under the name
# the archiver gives, PF[-NAME].tar.xz. "subpath" holds: only that folder.
BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"

# (the names of a task's postfuncs aren't in its signature)
do_ar_original[postfuncs] += "kiln_ar_shallow"
do_ar_original[vardeps] += "kiln_ar_shallow"
# A second run in a kept work folder would add its patches to the series again
do_ar_original[cleandirs] += "${ARCHIVER_OUTDIR}"
python kiln_ar_shallow() {
    import os, shutil, tempfile
    if d.getVarFlag('ARCHIVER_MODE', 'src') != 'original':
        return
    ld = bb.data.createCopy(d)
    ld.setVar('SRC_URI', '')
    for u in d.getVar('SRC_URI').split():
        decoded = bb.fetch2.decodeurl(u)
        if decoded[0] != 'git':
            continue
        decoded[5].pop('destsuffix', None)
        url = bb.fetch2.encodeurl(decoded)
        fetch = bb.fetch2.Fetch([url], ld)
        if os.path.isdir(fetch.localpath(url)):
            continue    # a clone: the archiver took it
        tmp = tempfile.mkdtemp(dir=d.getVar('ARCHIVER_WORKDIR'))
        fetch.unpack(tmp, (url,))
        for dp, dns, fs in os.walk(tmp):
            if '.git' in dns:
                shutil.rmtree(os.path.join(dp, '.git'))
                dns.remove('.git')
        if not any(fs for _, _, fs in os.walk(tmp)):
            bb.fatal("kiln: no source files for the archive from %s" % url)
        create_tarball(d, tmp + '/.', decoded[5].get('name', ''), d.getVar('ARCHIVER_OUTDIR'))
}
