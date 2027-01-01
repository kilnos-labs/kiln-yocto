#!/usr/bin/env python3
"""A Yocto build's licences and source code for a Kiln OS release, in the
layout of Buildroot's legal-info that Kiln's tools/publish_sources.sh puts
in kiln-os-TAG-licenses.tar.gz, so the unchanged publish step
(tools/release.sh --staged, SOURCES_FROM) can publish it.

usage: legal-info.py --tag TAG --out DIR [--config FILE]
                     IMAGE=TMPDIR:MACHINE:RECIPE[:EXTRA,EXTRA...] ...

IMAGE is the folder name in the tarball (main, recovery, neptune4max, ...),
TMPDIR the build's TMPDIR (DEPLOY_DIR_SRC and the licences in it), RECIPE
the image recipe (its license.manifest lists the recipes in it), EXTRA
recipes the release ships outside that image's root (a boot loader).
Needs the build with kas/legal-info.yml (archiver + kiln-legal.bbclass).

Writes in DIR:
  kiln-os-TAG-licenses.tar.gz   README.txt and per IMAGE: manifest.csv
                                (Buildroot's columns), licenses/PN-PV/,
                                yocto-build.txt (--config), legal-info.sha256
  sources/src-PN-PV-yocto.tar   per recipe: its original source archives,
                                its patches and series (OE's archiver,
                                ARCHIVER_MODE[src] = original); one per
                                recipe version over all images
  legal-check.txt               the check: every GPL/LGPL recipe of each
                                image has its source and every patch it
                                applies; exit 1 when one hasn't
"""
import csv
import glob
import hashlib
import io
import json
import os
import re
import shutil
import sys
import tarfile


def tar_add_tree(tar, src, arcroot):
    """Same bytes for the same content (publish_sources.sh: sorted names,
    mtime 0, owner root)."""
    for dp, dns, fs in os.walk(src):
        dns.sort()
        for n in sorted(fs):
            p = os.path.join(dp, n)
            ti = tar.gettarinfo(p, arcname=os.path.join(arcroot, os.path.relpath(p, src)))
            ti.mtime = 0
            ti.uid = ti.gid = 0
            ti.uname = ti.gname = ""
            if ti.isreg():
                with open(p, "rb") as f:
                    tar.addfile(ti, f)
            else:
                tar.addfile(ti)


def sha256(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for c in iter(lambda: f.read(1 << 20), b""):
            h.update(c)
    return h.hexdigest()


def manifest_recipes(path):
    """license.manifest: RECIPE NAME -> (version, licence) of the image."""
    out = {}
    cur = {}
    for line in open(path):
        line = line.rstrip("\n")
        if not line:
            if "RECIPE NAME" in cur:
                out.setdefault(cur["RECIPE NAME"], (cur.get("PACKAGE VERSION", ""), cur.get("LICENSE", "")))
            cur = {}
            continue
        k, _, v = line.partition(": ")
        cur[k] = v
    if "RECIPE NAME" in cur:
        out.setdefault(cur["RECIPE NAME"], (cur.get("PACKAGE VERSION", ""), cur.get("LICENSE", "")))
    return out


def legal_index(tmpdir):
    """Every kiln-legal.json in TMPDIR/deploy/sources: PN -> [(info, dir)]."""
    idx = {}
    for j in glob.glob(os.path.join(tmpdir, "deploy", "sources", "*", "*", "kiln-legal.json")):
        info = json.load(open(j))
        idx.setdefault(info["pn"], []).append((info, os.path.dirname(j)))
    return idx


def license_dir(tmpdir, pn, pv):
    """deploy/licenses/ARCH/PN with the recipe's version (recipeinfo)."""
    best = None
    for d in glob.glob(os.path.join(tmpdir, "deploy", "licenses", "*", pn)):
        ri = os.path.join(d, "recipeinfo")
        if not os.path.isfile(ri):
            continue
        v = re.search(r"^PV: (.*)$", open(ri).read(), re.M)
        if v and v.group(1) == pv:
            return d
        best = best or d
    return best


# Recipes whose source is another recipe's archive (the archiver keeps
# gcc's once, as gcc-source-VERSION)
def source_recipe(pn, idx):
    if pn in ("gcc-runtime", "libgcc", "libgcc-initial", "gcc-sanitizers") or pn.startswith("gcc-cross"):
        for k in idx:
            if k.startswith("gcc-source-"):
                return k
    return pn


def copyleft(lic):
    return re.search(r"\b(L?GPL|AGPL)", lic or "") is not None


def fetch(url, dest):
    """url into dest (the download cache) once."""
    import urllib.request
    if os.path.isfile(dest) and os.path.getsize(dest) > 0:
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    tmp = dest + ".part"
    with urllib.request.urlopen(url, timeout=300) as r, open(tmp, "wb") as f:
        shutil.copyfileobj(r, f)
    os.rename(tmp, dest)
    return dest


def extras(a, archives, src_out, readme, check):
    """What legal-info adds outside the recipes' own archives, as Kiln's
    publish_sources.sh does for Buildroot: the web interfaces' source (the
    images carry their built zips), upstream Klipper for the boards'
    firmware Kiln ships built, and the build itself (the layers)."""
    import subprocess
    pvs = {}
    for r in readme:
        pvs.setdefault(r[0], r[1])
    gh = {"fluidd": "fluidd-core/fluidd", "mainsail": "mainsail-crew/mainsail"}
    for pn, repo in gh.items():
        if pn not in pvs:
            continue
        v = pvs[pn]
        n = "src-%s-source-%s-yocto.tar.gz" % (pn, v)
        p = fetch("https://github.com/%s/archive/refs/tags/v%s.tar.gz" % (repo, v), os.path.join(a.dl, n))
        shutil.copy(p, os.path.join(src_out, n))
        archives[n] = os.path.join(src_out, n)
        readme.add((pn + "-source", v, "GPL-3.0-only", "%s (the image's %s.zip is built from it)" % (n, pn)))
        check.append("ok extra %s-source %s: %s" % (pn, v, n))
    if a.kiln:
        bm = open(os.path.join(a.kiln, "tools", "build_mcu.sh")).read()
        m = re.search(r"^\s*KLIPPER_REV=([0-9a-f]+)", bm, re.M)
        if not m:
            sys.exit("legal-info: no KLIPPER_REV in tools/build_mcu.sh")
        rev = m.group(1)
        full = rev
        cached = [f for f in os.listdir(a.dl) if f.startswith("src-klipper-mcu-" + rev[:12])] \
            if len(rev) >= 12 and os.path.isdir(a.dl) else []
        if cached:	# resolved and downloaded before (its name has the first 12)
            full = rev[:12]
        elif len(rev) < 40:
            out = subprocess.run(["git", "ls-remote", "https://github.com/Klipper3d/klipper.git"],
                                 capture_output=True, text=True, timeout=120).stdout
            full = next((l.split()[0] for l in out.splitlines() if l.startswith(rev)), "")
            if not full:
                import urllib.request
                with urllib.request.urlopen("https://api.github.com/repos/Klipper3d/klipper/commits/" + rev,
                                            timeout=60) as r:
                    full = json.load(r)["sha"]
        n = "src-klipper-mcu-%s-yocto.tar.gz" % full[:12]
        p = fetch("https://github.com/Klipper3d/klipper/archive/%s.tar.gz" % full, os.path.join(a.dl, n))
        shutil.copy(p, os.path.join(src_out, n))
        archives[n] = os.path.join(src_out, n)
        fl = os.path.join(a.kiln, "klipper", "mcu-dicts", "FLASHED")
        fv = open(fl).read().strip() if os.path.isfile(fl) else full[:12]
        readme.add(("klipper-mcu-firmware", fv, "GPL-3.0-only",
                    "%s (+ klipper/mcu-patches/ and klipper/mcu-configs/ in this repository)" % n))
        check.append("ok extra klipper-mcu %s: %s" % (full[:12], n))
    for spec in a.layer + a.kiln_layer:
        name, _, gd = spec.partition("=")
        g = ["git", "--no-optional-locks", "-c", "safe.directory=*", "-C", gd]
        rev = subprocess.run(g + ["rev-parse", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
        dirty = subprocess.run(g + ["status", "--porcelain", "--untracked-files=no"],
                               capture_output=True, text=True, check=True).stdout.strip()
        if dirty:
            sys.exit("legal-info: %s has uncommitted changes: archive a commit" % gd)
        n = "src-%s-%s-yocto.tar.gz" % (name, rev[:12])
        dst = os.path.join(src_out, n)
        with open(dst, "wb") as f:
            gz = subprocess.Popen(["gzip", "-n", "-9"], stdin=subprocess.PIPE, stdout=f)
            subprocess.run(g + ["archive", "--prefix=%s-%s/" % (name, rev[:12]), rev], stdout=gz.stdin, check=True)
            gz.stdin.close()
            if gz.wait():
                sys.exit("legal-info: gzip failed for " + n)
        archives[n] = dst
        lic = {"bitbake": "GPL-2.0-only", "openembedded-core": "MIT", "meta-openembedded": "MIT",
               "meta-swupdate": "MIT", "kiln-yocto": "GPL-3.0-or-later"}.get(name, "GPL-3.0-or-later" if spec in a.kiln_layer else "NOASSERTION")
        readme.add((name, rev[:12], lic, "%s (build layer)" % n))
        check.append("ok layer %s %s: %s" % (name, rev[:12], n))


def pinned(kiln):
    """(url, commit) of the printers' repositories this kiln-os takes files from"""
    import tomllib
    p = os.path.join(kiln or "", "tools", "printer-repos.toml")
    if not kiln or not os.path.isfile(p):
        return []
    with open(p, "rb") as f:
        return [(r["url"], r["commit"]) for r in tomllib.load(f).get("repos", {}).values() if r.get("commit")]


def main(argv):
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--config", help="build description for yocto-build.txt")
    ap.add_argument("--repo", default="kilnos-labs/kiln-os", help="GitHub repository (README links)")
    ap.add_argument("--kiln", help="the Kiln checkout (tools/build_mcu.sh's Klipper, klipper/mcu-dicts)")
    ap.add_argument("--layer", action="append", default=[], metavar="NAME=GITDIR",
                    help="a build layer's repository, archived at its HEAD (git archive)")
    ap.add_argument("--kiln-layer", action="append", default=[], metavar="NAME=GITDIR",
                    help="the same for a printer's repository (kas/printers.yml), under Kiln's licence")
    ap.add_argument("--dl", default="/scratch/downloads/kiln-legal", help="download cache for the extras")
    ap.add_argument("images", nargs="+")
    a = ap.parse_args(argv)
    tag, out = a.tag, os.path.abspath(a.out)
    name = "kiln-os-%s-licenses" % tag
    work = os.path.join(out, ".work")
    shutil.rmtree(work, ignore_errors=True)
    L = os.path.join(work, name)
    src_out = os.path.join(out, "sources")
    os.makedirs(L)
    os.makedirs(src_out, exist_ok=True)
    check, bad, archives = [], 0, {}
    readme = set()	# (package, version, licence, where)
    folders = []
    for spec in a.images:
        img, _, rest = spec.partition("=")
        parts = rest.split(":")
        tmpdir, machine, recipe = parts[0], parts[1], parts[2]
        extra = [x for x in (parts[3].split(",") if len(parts) > 3 else []) if x]
        folders.append(img)
        # one per root filesystem; a build that went on after do_rootfs leaves
        # a newer folder without the list
        mdir = sorted(os.path.dirname(m) for m in glob.glob(os.path.join(
            tmpdir, "deploy", "licenses", machine, "%s-%s.rootfs-*" % (recipe, machine), "license.manifest")))
        if not mdir:
            sys.exit("legal-info: no license.manifest of %s in %s" % (recipe, tmpdir))
        recipes = manifest_recipes(os.path.join(mdir[-1], "license.manifest"))
        idx = legal_index(tmpdir)
        for x in extra:
            if x in idx:
                info = idx[x][0][0]
                recipes.setdefault(x, (info["pv"], info["license"]))
            else:
                recipes.setdefault(x, ("", ""))
        D = os.path.join(L, img)
        os.makedirs(os.path.join(D, "licenses"))
        rows = []
        check.append("== %s (%s, %s: %d recipes)" % (img, recipe, os.path.basename(mdir[-1]), len(recipes)))
        for pn in sorted(recipes):
            pv, lic = recipes[pn]
            spn = source_recipe(pn, idx)
            cands = idx.get(spn, [])
            # the archive of that recipe's version (several after rebuilds)
            pick = None
            for info, d in cands:
                if spn != pn or info["pv"] == pv or not pv:
                    pick = (info, d) if pick is None or info["pf"] > pick[0]["pf"] else pick
            problem = []
            arch_name = ""
            if pick is None:
                problem.append("no archive (not built with kas/legal-info.yml?)")
                info = {"pv": pv, "license": lic, "license_files": [], "sites": [], "patches": [], "archived": False, "reason": "missing"}
            else:
                info, d = pick
                lic = lic or info["license"]
                if not info["archived"]:
                    problem.append("not archived: %s" % info["reason"])
                else:
                    files = set(os.listdir(d)) - {"kiln-legal.json"}
                    srcs = [f for f in files if not f.startswith("series")
                            and f not in {p["file"] for p in info["patches"]}]
                    if not srcs:
                        problem.append("no source archive in %s" % d)
                    miss = [p["file"] for p in info["patches"] if p["file"] not in files]
                    if miss:
                        problem.append("patches missing: %s" % " ".join(miss))
                    if info["patches"] and not any(f.startswith("series") for f in files):
                        problem.append("no patch series")
                    base = info["pn"] if info["pn"].endswith("-" + info["pv"]) else "%s-%s" % (info["pn"], info["pv"])
                    arch_name = "src-%s-yocto.tar" % base
                    arch_name = re.sub(r"[^A-Za-z0-9._+-]", "_", arch_name)
                    if arch_name not in archives:
                        p = os.path.join(src_out, arch_name)
                        with tarfile.open(p, "w", format=tarfile.GNU_FORMAT) as t:
                            tar_add_tree(t, d, arch_name[:-4])
                        archives[arch_name] = p
            # licence texts
            ld = license_dir(tmpdir, pn, pv) or (license_dir(tmpdir, spn, info["pv"]) if spn != pn else None)
            lfiles = []
            if ld:
                dst = os.path.join(D, "licenses", "%s-%s" % (pn, pv or info["pv"]))
                for f in sorted(os.listdir(ld)):
                    if f == "recipeinfo":
                        continue
                    os.makedirs(dst, exist_ok=True)
                    shutil.copy(os.path.join(ld, f), dst)
                    lfiles.append(f)
            elif copyleft(lic):
                problem.append("no licence texts")
            readme.add((pn, pv or info["pv"], lic, arch_name or ("this repository at %s" % tag
                        if not info.get("sites") else "-")))
            rows.append([pn, pv or info["pv"], lic, " ".join(lfiles), arch_name,
                         " ".join(info.get("sites", [])) or "local (Kiln OS repository or layer files)", ""])
            cl = copyleft(lic)
            if problem and cl:
                bad += 1
                check.append("MISSING %s %s [%s]: %s" % (pn, pv, lic, "; ".join(problem)))
            elif problem:
                check.append("note %s %s [%s]: %s" % (pn, pv, lic, "; ".join(problem)))
            elif cl:
                check.append("ok %s %s [%s]: %s, %d patches" % (pn, pv, lic, arch_name, len(info["patches"])))
        with open(os.path.join(D, "manifest.csv"), "w", newline="") as f:
            w = csv.writer(f, quoting=csv.QUOTE_ALL, lineterminator="\n")
            w.writerow(["PACKAGE", "VERSION", "LICENSE", "LICENSE FILES", "SOURCE ARCHIVE",
                        "SOURCE SITE", "DEPENDENCIES WITH LICENSES"])
            w.writerows(rows)
        if a.config:
            shutil.copy(a.config, os.path.join(D, "yocto-build.txt"))
        with open(os.path.join(D, "legal-info.sha256"), "w") as f:
            for r in rows:
                if r[4]:
                    f.write("%s  sources/%s\n" % (sha256(archives[r[4]]), r[4]))
            for dp, dns, fs in sorted(os.walk(os.path.join(D, "licenses"))):
                for n in sorted(fs):
                    p = os.path.join(dp, n)
                    f.write("%s  %s\n" % (sha256(p), os.path.relpath(p, D)))
    extras(a, archives, src_out, readme, check)
    with open(os.path.join(L, "README.txt"), "w") as f:
        f.write("Kiln OS %s: licences and source code\n\n" % tag)
        f.write("Built with Yocto (OpenEmbedded). Licence texts: main/licenses/ (main OS),\n"
                "recovery/licenses/ (recovery OS), neptune4max/licenses/ (the Elegoo\n"
                "Neptune 4 Max's main OS), the other printers' by their names; %s here.\n" % ", ".join(folders))
        f.write("Package list with licences and original download sites: */manifest.csv.\n"
                "sha256 of every source archive and licence text: */legal-info.sha256.\n"
                "The layers and revisions the images were built from: */yocto-build.txt.\n\n")
        f.write("Source archives: https://github.com/%s/releases/tag/sources\n" % a.repo)
        f.write("Each src-PACKAGE-VERSION-yocto.tar holds the original source as downloaded,\n"
                "the patches applied to it and their order (series).\n")
        f.write("Kiln OS's own code: https://github.com/%s/tree/%s\n" % (a.repo, tag))
        own = pinned(a.kiln)
        if own:
            f.write("The printers' own files of it (the folder kiln-os/ of each):\n")
            f.writelines("%s/tree/%s\n" % (url.removesuffix(".git"), c) for url, c in own)
        f.write("\n")
        f.write("PACKAGE | VERSION | LICENCE | SOURCE\n")
        for r in sorted(readme):
            f.write(" | ".join(r) + "\n")
    tgz = os.path.join(out, name + ".tar.gz")
    with open(tgz, "wb") as raw:
        import gzip
        with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as gz:
            with tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as t:
                tar_add_tree(t, L, name)
    shutil.rmtree(work)
    with open(os.path.join(src_out, "SHA256SUMS"), "w") as f:
        for n in sorted(archives):
            f.write("%s  %s\n" % (sha256(archives[n]), n))
    check.append("%d source archives, %d bytes; %s %d bytes"
                 % (len(archives), sum(os.path.getsize(p) for p in archives.values()),
                    os.path.basename(tgz), os.path.getsize(tgz)))
    check.append("legal-info: %s (%d copyleft recipes without full source)" % ("FAIL" if bad else "PASS", bad))
    open(os.path.join(out, "legal-check.txt"), "w").write("\n".join(check) + "\n")
    print("\n".join(c for c in check if not c.startswith("ok ")))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
