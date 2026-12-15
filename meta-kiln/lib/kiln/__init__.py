# Helpers for the Kiln OS layers (addpylib in conf/layer.conf)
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
