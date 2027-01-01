# Helpers for the Kiln OS layers (addpylib in conf/layer.conf)
import os
import re
import subprocess


def git(d, args, default=""):
    """Run git in KILN_SRC (the kas checkout of the Kiln tree); default on error."""
    src = d.getVar("KILN_SRC")
    try:
        out = subprocess.run(["git", "-C", src] + args.split(), check=True,
                             capture_output=True, text=True).stdout
        return out.strip()
    except (OSError, subprocess.CalledProcessError, TypeError):
        return default


def boot_date(d, folder):
    """The date in FOLDER/boot-date of the Kiln tree (kiln-os,
    tools/boot_dates.py), "" when there is no such file; one without a date
    stops the build."""
    path = os.path.join(d.getVar("KILN_SRC") or "", folder, "boot-date")
    if not os.path.exists(path):
        return ""
    with open(path, encoding="utf-8") as f:
        m = re.search(r"^date ([0-9]{10})$", f.read(), re.M)
    if not m:
        raise ValueError("%s: no date" % path)
    return m[1]
