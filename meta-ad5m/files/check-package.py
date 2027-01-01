#!/usr/bin/env python3
"""An Adventurer 5M update file, unpacked as the printer does it.

usage: check-package.py UPDATE.tar KILN_UPDATE QEMU_ARM WORKDIR

The image's own BusyBox (under qemu-user) unpacks the file the way
kiln-update and install.sh do; then kiln-update's own code compares every
file with manifest.json. Run as a normal user, so BusyBox can't set owners
or keep setuid: those are compared between the list and the inner tar's
headers.
"""
import hashlib
import importlib.machinery
import importlib.util
import os
import shutil
import subprocess
import sys
import tarfile

update, tool, qemu, work = sys.argv[1:]
sys.dont_write_bytecode = True
# BusyBox gives a normal user's files the tar's modes less the umask (root,
# as on the printer, gets them whole)
os.umask(0)
loader = importlib.machinery.SourceFileLoader("kiln_update", tool)
ku = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("kiln_update", loader))
loader.exec_module(ku)
new, seed = work + "/new", work + "/seed"
shutil.rmtree(work, ignore_errors=True)
os.makedirs(new + "/root")
os.makedirs(seed)

# BusyBox and its libraries out of the inner tar first
owners = {}
with tarfile.open(update) as outer:
    with tarfile.open(fileobj=outer.extractfile("rootfs.tar.gz"),
                      mode="r|gz") as inner:
        for m in inner:
            name = os.path.normpath(m.name)
            owners[name] = (m.mode & 0o7777, m.uid, m.gid)
            if name.startswith("bin/busybox") or name == "lib" or \
                    (name.startswith("lib/") and name.count("/") == 1):
                if m.isfile():
                    m.mode |= 0o600
                inner.extract(m, seed, filter="tar")
real = os.path.realpath(seed + "/bin/busybox")
busybox = next(p for p in (real, seed + "/bin/busybox.nosuid")
               if p.startswith(os.path.realpath(seed)) and os.path.isfile(p))


def applet(*args, **more):
    # LD_PRELOAD: pseudo's, not for the target's programs
    return subprocess.Popen([qemu, "-L", seed, "-U", "LD_PRELOAD", busybox,
                             *args], **more)


def done(*programs):
    if any([p.wait() for p in programs]):
        sys.exit("check-package: BusyBox can't unpack %s" % update)


done(applet("tar", "-xf", update, "-C", new, "manifest.json"))
out = applet("tar", "-xOf", update, "rootfs.tar.gz", stdout=subprocess.PIPE)
plain = applet("gzip", "-dc", stdin=out.stdout, stdout=subprocess.PIPE)
out.stdout.close()
tar = applet("tar", "-xpf", "-", "-C", new + "/root", stdin=plain.stdout)
plain.stdout.close()
done(tar, plain, out)

m = ku.manifest(new + "/manifest.json")
bad = ["%s: mode or owner in the tar" % n for n, f in m["files"].items()
       if f[0] != "l" and owners.get(n) != tuple(f[1:4])]
files = {n: f if f[0] == "l" else
         [f[0], f[1] & 0o1777, os.getuid(), os.getgid()] + f[4:]
         for n, f in m["files"].items()}


def digest(name):
    """kiln-update's; a file its owner can't read (sudo, 4111) is read too"""
    mode = os.stat(name).st_mode
    os.chmod(name, mode | 0o400)
    with open(name, "rb") as f:
        data = hashlib.sha256(f.read()).hexdigest()
    os.chmod(name, mode)
    return data


ku.digest = digest
bad += ku.differences(new + "/root", files)
if bad:
    sys.exit("check-package: %d files are not right: %s" %
             (len(bad), "; ".join(bad[:10])))
print("check-package: %s, %d files right, %d MB on the printer" %
      (m["version"], len(files), m["size"] >> 20))
