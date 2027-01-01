# Boot smoke check of a finished root filesystem, run with the target's own
# programs under qemu-user (qemu -L ROOTFS): what Kiln's start scripts need
# from it before anything can be tested on a printer.
#
#   users     every user the start scripts and nginx.conf run as or chown
#             to (start-stop-daemon -c, su, chown/chgrp, nginx "user"),
#             plus root: looked up through the image's own NSS (BusyBox
#             id, so /etc/nsswitch.conf and the libnss modules it names),
#             and its named groups resolved; with python3 in the image,
#             every passwd/group entry through pwd/grp too
#   nss       every service nsswitch.conf names for passwd, group, shadow
#             and hosts has its module (files and dns are in libc)
#   programs  every command the S-scripts run exists in the image (PATH,
#             or an absolute path); each ELF among them, and each
#             script's interpreter, has all its libraries (the dynamic
#             loader's LD_TRACE_LOADED_OBJECTS list, as ldd)
#   boot      every /usr/libexec path the S-scripts' code names exists and
#             is executable; with /etc/kiln/health.conf (Kiln's boot-
#             health): CONFIRM is ssh or printer-stack, each *_CMD's
#             program exists, the Neptune's confirm-by-printer-stack
#             marker agrees, and for printer-stack printer-health is there
#             and its Python modules load
#   content   /etc/kiln-content-id (S99ad5x-booted's release key): when a
#             start script reads it, there; 16 hex digits; the same as a
#             fresh recompute of the final tree (content_id(), Kiln's rule)
#
# Used by classes/kiln-rootfs-smoke.bbclass on every image, and standalone
# on an unpacked image:  python3 -m kiln.rootfs_smoke ROOTFS QEMU
# (scripts/rootfs-smoke.sh). Returns a list of problems; empty is a pass.

import os
import re
import subprocess

PATH_DIRS = ("bin", "sbin", "usr/bin", "usr/sbin")

# ash/POSIX shell words that are not programs
SHELL_WORDS = set("""
    if then else elif fi case esac for while until do done in function
    select time ! { } [[ ]] . : true false test [ echo printf read cd
    exit return set unset export local shift trap wait eval exec break
    continue umask alias unalias type command getopts hash readonly
    source let ulimit kill jobs fg bg times pwd
""".split())


def _in_root(root, path):
    """The path inside root, links resolved inside root (no escape)."""
    parts = path.strip("/").split("/")
    cur = ""
    seen = 0
    i = 0
    while i < len(parts):
        p = parts[i]
        i += 1
        if p in ("", "."):
            continue
        if p == "..":
            cur = os.path.dirname(cur)
            continue
        nxt = cur + "/" + p
        full = root + nxt
        if os.path.islink(full):
            seen += 1
            if seen > 40:
                return None
            t = os.readlink(full)
            rest = parts[i:]
            if t.startswith("/"):
                parts = t.strip("/").split("/") + rest
                cur = ""
            else:
                parts = t.split("/") + rest
            i = 0
            continue
        cur = nxt
    return root + cur


def _exists(root, path):
    p = _in_root(root, path)
    return p is not None and os.path.exists(p)


def _resolve_cmd(root, word):
    if word.startswith("/"):
        return word if _exists(root, word) else None
    for d in PATH_DIRS:
        if _exists(root, "/%s/%s" % (d, word)):
            return "/%s/%s" % (d, word)
    return None


def _run(qemu, root, args, env=None):
    # under pseudo (the build's smoke task) qemu itself keeps libpseudo;
    # the target's programs mustn't get it (an x86-64 library: the target
    # loader warns on stderr)
    cmd = [qemu, "-L", root, "-U", "LD_PRELOAD"]
    for k, v in (env or {}).items():
        cmd += ["-E", "%s=%s" % (k, v)]
    try:
        r = subprocess.run(cmd + args, capture_output=True, text=True, timeout=60,
                           errors="replace", cwd=root)
        return r.returncode, r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return 124, "timeout"


def _elf_interp(path):
    """The ELF's PT_INTERP (its dynamic loader), None when static or not ELF."""
    import struct
    with open(path, "rb") as f:
        d = f.read(1 << 20)
    if d[:4] != b"\x7fELF":
        return None
    le = "<" if d[5] == 1 else ">"
    if d[4] == 1:
        phoff, = struct.unpack_from(le + "I", d, 28)
        phentsize, phnum = struct.unpack_from(le + "HH", d, 42)
        for i in range(phnum):
            t, off, _, _, fsz = struct.unpack_from(le + "IIIII", d, phoff + i * phentsize)
            if t == 3:
                return d[off:off + fsz].split(b"\0")[0].decode()
    else:
        phoff, = struct.unpack_from(le + "Q", d, 32)
        phentsize, phnum = struct.unpack_from(le + "HH", d, 54)
        for i in range(phnum):
            t, _, off, _, _, fsz = struct.unpack_from(le + "IIQQQQ", d, phoff + i * phentsize)
            if t == 3:
                return d[off:off + fsz].split(b"\0")[0].decode()
    return None


def _busybox(root):
    for b in ("/bin/busybox.nosuid", "/bin/busybox"):
        p = _in_root(root, b)
        if p and os.path.isfile(p):
            return p
    return None


def _functions(text):
    return set(re.findall(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)", text, re.M))


def _code_only(text):
    """The script with comments, here-document bodies and quoted text blanked
    (newlines kept); command substitutions inside double quotes kept, as
    they run commands. Quotes may span lines."""
    out = []
    i, n = 0, len(text)
    heredocs = []
    line_start = True
    while i < n:
        c = text[i]
        if line_start and heredocs:
            end = text.find("\n", i)
            end = n if end < 0 else end
            if text[i:end].strip() == heredocs[0]:
                heredocs.pop(0)
            out.append("\n")
            i = end + 1
            continue
        line_start = False
        if c == "\n":
            out.append(c)
            line_start = True
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            out.append("  " if text[i + 1] != "\n" else " \n")
            i += 2
            continue
        if c == "#" and (i == 0 or text[i - 1] in " \t\n;"):
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "'":
            j = text.find("'", i + 1)
            j = n if j < 0 else j
            out.append(" " + "".join("\n" if ch == "\n" else " " for ch in text[i + 1:j]) + " ")
            i = j + 1
            continue
        if c == '"':
            j = i + 1
            buf = []
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 2
                    continue
                if text.startswith("$(", j):
                    depth, k = 1, j + 2
                    while k < n and depth:
                        depth += {"(": 1, ")": -1}.get(text[k], 0)
                        k += 1
                    buf.append(" ; " + text[j + 2:k - 1] + " ; ")
                    j = k
                    continue
                buf.append("\n" if text[j] == "\n" else " ")
                j += 1
            out.append(" " + "".join(buf) + " ")
            i = j + 1
            continue
        m = re.match(r"<<-?\s*['\"]?([A-Za-z_][A-Za-z0-9_]*)['\"]?", text[i:])
        if m:
            heredocs.append(m.group(1))
            out.append(" " * len(m.group(0)))
            i += len(m.group(0))
            continue
        out.append(c)
        i += 1
    return "".join(out)


def _command_words(text):
    """First word of each simple command (a shell split good enough for
    Kiln's start scripts): case labels, assignments and redirections
    skipped."""
    words = set()
    for line in _code_only(text).splitlines():
        # case labels: "start)", "stop|restart)", "*)" at the start of a line
        line = re.sub(r"^\s*\(?[\w.*|\" /:-]+\)(?!\))", " ", line)
        for seg in re.split(r"\|\||&&|;;|[;|&(){}`]|\$\(|\bthen\b|\bdo\b|\belse\b|\bif\b|\bwhile\b|\buntil\b|\b!\s", line):
            toks = seg.split()
            while toks and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", toks[0]) or toks[0] in ("!", "exec", "command", "nohup")):
                toks = toks[1:]
            if not toks:
                continue
            w = toks[0]
            if w.endswith(")") or w.startswith(("$", "-", "<", ">", "'", '"', "*")) or "=" in w:
                continue
            if re.match(r"^[0-9]*[<>]", w):
                continue
            if not re.match(r"^[A-Za-z0-9_./+-]+$", w) or w in SHELL_WORDS:
                continue
            words.add(w)
    return words


def _sourced_functions(root, text):
    names = set()
    for m in re.finditer(r"(?:^|[\s;])\.\s+\"?([^\s\";]+)", text):
        path = m.group(1)
        # ${VAR:-/default/path}: the default
        path = re.sub(r"\$\{[A-Za-z_][A-Za-z0-9_]*:-([^}]*)\}", r"\1", path)
        if "$" in path:
            path = re.sub(r"\$\{?AD5X_LIB\}?|\$LIB", "/usr/lib/ad5x", path)
        p = _in_root(root, path) if path.startswith("/") else None
        if p and os.path.isfile(p):
            names |= _functions(open(p, errors="replace").read())
    return names


def _users(root, texts, nginx):
    users, groups = {"root"}, set()
    for t in texts:
        for m in re.finditer(r"start-stop-daemon\b(?:(?![ \t]--[ \t])[^\n])*?[ \t](?:-c|--chuid)[ \t]+([A-Za-z_][\w-]*)(?::([A-Za-z_][\w-]*))?", t):
            users.add(m.group(1))
            if m.group(2):
                groups.add((m.group(1), m.group(2)))
        for m in re.finditer(r"\bchown[ \t]+(?:-[A-Za-z]+[ \t]+)*([A-Za-z_][\w-]*)(?::([A-Za-z_][\w-]*))?[ \t]", t):
            users.add(m.group(1))
            if m.group(2):
                groups.add((m.group(1), m.group(2)))
        for m in re.finditer(r"\bsu[ \t]+(?:-[a-z][ \t]+\S+[ \t]+|-[ \t]+)*([A-Za-z_][\w-]*)[ \t]+-c\b", t):
            users.add(m.group(1))
    if nginx:
        m = re.search(r"^\s*user\s+([A-Za-z_][\w-]*)(?:\s+([A-Za-z_][\w-]*))?\s*;", nginx, re.M)
        if m:
            users.add(m.group(1))
            if m.group(2):
                groups.add((m.group(1), m.group(2)))
    return users, groups


def _pysh_execs(name, text):
    """Commands the script runs, by bitbake's ShellParser; None when it
    can't parse the script ($((...)) replaced first: pysh has no
    arithmetic)."""
    try:
        from bb.codeparser import ShellParser
        from bb.pysh import pyshyacc
    except Exception:       # no bitbake, or one this Python can't load
        return None
    import logging
    t = re.sub(r"\$\(\((?:[^()]|\([^()]*\))*\)\)", "0", text)

    class Quiet(ShellParser):
        # ShellParser reports a script (or a $(...) in it) it can't parse
        # with bb.error, which fails the whole build: raise only
        def _parse_shell(self, value):
            tokens, _ = pyshyacc.parse(value, eof=True, debug=False)
            self.process_tokens(tokens)

    try:
        return set(Quiet(name, logging.getLogger("kiln-smoke")).parse_shell(t))
    except Exception:
        return None


def check(root, qemu, optional=()):
    problems, notes = [], []
    root = os.path.abspath(root)
    init = os.path.join(root, "etc/init.d")
    scripts = sorted(f for f in os.listdir(init) if f.startswith("S")) if os.path.isdir(init) else []
    texts = {}
    for s in scripts:
        p = os.path.join(init, s)
        if os.path.isfile(p) and not os.path.islink(p):
            texts[s] = open(p, errors="replace").read()
    nginx_p = _in_root(root, "/etc/nginx/nginx.conf")
    nginx = open(nginx_p, errors="replace").read() if nginx_p and os.path.isfile(nginx_p) else ""

    # nss
    nss_p = _in_root(root, "/etc/nsswitch.conf")
    if nss_p and os.path.isfile(nss_p):
        for line in open(nss_p, errors="replace"):
            m = re.match(r"^\s*([a-z]+)\s*:\s*(.*)", line)
            if not m:
                continue
            for svc in re.findall(r"\b([a-z_]+)\b(?![^\[]*\])", m.group(2)):
                if svc in ("files", "dns"):
                    continue
                if not any(_exists(root, "/%s/libnss_%s.so.2" % (d, svc)) for d in ("lib", "usr/lib")):
                    problems.append("nss: %s uses '%s', but libnss_%s.so.2 is not in the image"
                                    % (m.group(1), svc, svc))

    # users
    bb = _busybox(root)
    users, groups = _users(root, [_code_only(x) for x in texts.values()], nginx)
    if not bb:
        problems.append("users: no BusyBox to run id with")
    else:
        for u in sorted(users):
            rc, out = _run(qemu, root, [bb, "id", u])
            if rc != 0 or not out.startswith("uid="):
                problems.append("users: '%s' does not resolve (id: %s)" % (u, out.strip().splitlines()[0] if out.strip() else rc))
            else:
                notes.append("id %s: %s" % (u, out.strip()))
    gnames = sorted({g for _, g in groups})
    py = _resolve_cmd(root, "python3")
    if not py:
        # no python (recovery): named groups checked in /etc/group itself
        gp = _in_root(root, "/etc/group")
        have = {l.split(":")[0] for l in open(gp, errors="replace")} if gp and os.path.isfile(gp) else set()
        for g in gnames:
            if g not in have:
                problems.append("users: group '%s' is not in /etc/group" % g)
    if py:
        rc, out = _run(qemu, root, [_in_root(root, py), "-I", "-c",
            "import pwd, grp\n"
            "bad = []\n"
            "for n in %r:\n"
            "  try: grp.getgrnam(n)\n"
            "  except KeyError: bad.append('named-group ' + n)\n" % (gnames,) +
            "for l in open('/etc/passwd'):\n"
            "  n = l.split(':')[0]\n"
            "  try: pwd.getpwnam(n)\n"
            "  except KeyError: bad.append('user ' + n)\n"
            "for l in open('/etc/group'):\n"
            "  n = l.split(':')[0]\n"
            "  try: grp.getgrnam(n)\n"
            "  except KeyError: bad.append('group ' + n)\n"
            "print('BAD ' + ' '.join(bad) if bad else 'OK')\n"])
        if rc != 0 or not out.strip().endswith("OK"):
            problems.append("users: python pwd/grp lookups fail: %s" % out.strip().splitlines()[-1:])

    # programs: functions of every Kiln shell library count as known (they
    # are sourced, sometimes through a variable path); a name the script
    # tests for first (command -v / which NAME) is optional
    libfuncs = set()
    for d in ("usr/lib", "usr/share"):
        base = os.path.join(root, d)
        for dp, dns, fs in os.walk(base):
            dns[:] = [x for x in dns if not x.startswith(("python", "node", "perl", "modules", "firmware"))]
            for f in fs:
                fp = os.path.join(dp, f)
                if f.endswith(".sh") and os.path.isfile(fp) and not os.path.islink(fp):
                    libfuncs |= _functions(open(fp, errors="replace").read())
    # Commands come from bitbake's own shell parser (pysh) where it parses
    # the script (exact: a missing program fails); where it doesn't (pysh
    # lacks some constructs), from a rough scan, whose misses are warnings
    progs, rough = {}, {}
    for s, t in texts.items():
        funcs = _functions(t) | _sourced_functions(root, t) | libfuncs
        opt = set(re.findall(r"(?:command\s+-v|which)\s+([A-Za-z0-9_.+-]+)", t)) | set(optional)
        words = _pysh_execs(s, t)
        target = progs
        if words is None:
            words, target = _command_words(t), rough
        for w in words:
            if (w in funcs or w == s or w in opt or w in SHELL_WORDS
                    or not re.match(r"^[A-Za-z0-9_./+-]+$", w)):
                continue
            target.setdefault(w, set()).add(s)
    resolved = {}
    for w, where in sorted(progs.items()):
        r = _resolve_cmd(root, w)
        if r is None:
            problems.append("programs: '%s' not in the image (%s)" % (w, " ".join(sorted(where))))
        else:
            resolved[w] = r
    for w, where in sorted(rough.items()):
        if w in progs:
            continue
        r = _resolve_cmd(root, w)
        if r is None:
            notes.append("warning: '%s' not found (rough scan of %s)" % (w, " ".join(sorted(where))))
        else:
            resolved[w] = r
    for s in texts:
        resolved.setdefault(s, "/etc/init.d/" + s)
    checked = set()
    for w, path in sorted(resolved.items()):
        real = _in_root(root, path)
        if not real or real in checked or not os.path.isfile(real):
            continue
        checked.add(real)
        with open(real, "rb") as f:
            head = f.read(256)
        targets = []
        if head.startswith(b"\x7fELF"):
            targets.append(real)
        elif head.startswith(b"#!"):
            interp = head[2:].split(b"\n")[0].strip().split()[0].decode(errors="replace")
            ip = _in_root(root, interp)
            if not ip or not os.path.exists(ip):
                problems.append("programs: %s's interpreter %s is not in the image" % (path, interp))
                continue
            if ip not in checked:
                checked.add(ip)
                targets.append(ip)
        for tgt in targets:
            interp = _elf_interp(tgt)
            if interp is None:
                continue        # static, or not an ELF: nothing to load
            ld = _in_root(root, interp)
            if not ld or not os.path.isfile(ld):
                problems.append("programs: %s's loader %s is not in the image" % (tgt[len(root):], interp))
                continue
            # the loader lists the libraries and stops: the program never runs
            rc, out = _run(qemu, root, [ld, "--list", tgt])
            miss = [l.strip() for l in out.splitlines() if "not found" in l]
            if miss or rc != 0:
                problems.append("programs: %s misses %s" % (tgt[len(root):], ", ".join(miss) or out.strip()[:200]))
    _boot_confirm(root, qemu, texts, py, problems, notes, optional)
    _content_id_check(root, texts, problems, notes)
    notes.append("%d start scripts, %d users, %d programs, %d binaries checked"
                 % (len(texts), len(users), len(resolved), len(checked)))
    return problems, notes


CONTENT_ID_SKIP = ("./etc/ad5x-release", "./etc/kiln-content-id")


def content_id(root):
    """The main OS's content ID, computed here on its own (Kiln's
    board/common/content_id.py's rule): sha256 over every file and link,
    sorted by path ("./" + relative), a file's "PATH MODE SHA256", a link's
    "PATH l TARGET" (directories, owners, times, devices not), without
    /etc/ad5x-release and /etc/kiln-content-id; its first 16 hex digits."""
    import hashlib
    import stat
    paths = []
    for dp, dns, fs in os.walk(root):
        for n in fs + [x for x in dns if os.path.islink(os.path.join(dp, x))]:
            paths.append("./" + os.path.relpath(os.path.join(dp, n), root))
    h = hashlib.sha256()
    for rel in sorted(paths):
        if rel in CONTENT_ID_SKIP:
            continue
        full = os.path.join(root, rel)
        st = os.lstat(full)
        if stat.S_ISLNK(st.st_mode):
            h.update(("%s l %s\n" % (rel, os.readlink(full))).encode())
        elif stat.S_ISREG(st.st_mode):
            f = hashlib.sha256()
            mode = stat.S_IMODE(st.st_mode)
            # a tree unpacked as a user (not under pseudo): a file its owner
            # can't read (sudo 4111) is made readable for the read only
            unreadable = not os.access(full, os.R_OK)
            if unreadable:
                os.chmod(full, mode | stat.S_IRUSR)
            try:
                with open(full, "rb") as fh:
                    for chunk in iter(lambda: fh.read(1 << 20), b""):
                        f.update(chunk)
            finally:
                if unreadable:
                    os.chmod(full, mode)
            h.update(("%s %o %s\n" % (rel, mode, f.hexdigest())).encode())
    return h.hexdigest()[:16]


def _content_id_check(root, texts, problems, notes):
    """/etc/kiln-content-id (Kiln's boot-health, ac6a49d7 on): required when
    a start script reads it (S99ad5x-booted's release key); when there, 16
    hex digits and the ID of this final tree."""
    p = os.path.join(root, "etc/kiln-content-id")
    if not os.path.lexists(p):
        readers = sorted(s for s, t in texts.items() if "kiln-content-id" in _code_only(t))
        if readers:
            problems.append("content ID: %s read /etc/kiln-content-id, which is not in the image"
                            % " ".join(readers))
        return
    if os.path.islink(p) or not os.path.isfile(p):
        problems.append("content ID: /etc/kiln-content-id is not a file")
        return
    have = open(p, errors="replace").read()
    if not re.match(r"^[0-9a-f]{16}\n?$", have):
        problems.append("content ID: /etc/kiln-content-id is %r, not 16 hex digits" % have[:40])
        return
    want = content_id(root)
    if have.strip() != want:
        problems.append("content ID: /etc/kiln-content-id says %s, the final tree is %s "
                        "(something changed it after the ID was written)" % (have.strip(), want))
    else:
        notes.append("content ID %s (matches the final tree)" % want)


def _py_imports(text):
    """Absolute module names a Python script imports (anywhere in it)."""
    import ast
    mods = set()
    for node in ast.walk(ast.parse(text)):
        if isinstance(node, ast.Import):
            mods |= {a.name for a in node.names}
        elif isinstance(node, ast.ImportFrom) and not node.level and node.module:
            mods.add(node.module)
    return sorted(mods)


def _boot_confirm(root, qemu, texts, py, problems, notes, optional=()):
    """Boot confirmation (Kiln's boot-health): the helpers the start scripts
    run by absolute path (setsid /usr/libexec/..., HELPER=${X:-/usr/libexec/
    ...}; the parser only sees setsid or an assignment), and with
    /etc/kiln/health.conf, its CONFIRM rule and printer-health itself."""
    for s, t in sorted(texts.items()):
        for p in sorted(set(re.findall(r"(?<![\w.])(/usr/libexec/[A-Za-z0-9_./+-]+)", _code_only(t)))):
            real = _in_root(root, p)
            if not real or not os.path.isfile(real):
                if p in optional:
                    notes.append("%s names %s, which this image doesn't need" % (s, p))
                    continue
                problems.append("boot: %s runs %s, which is not in the image" % (s, p))
            elif not os.access(real, os.X_OK):
                problems.append("boot: %s runs %s, which is not executable" % (s, p))
    hc = _in_root(root, "/etc/kiln/health.conf")
    if not hc or not os.path.isfile(hc):
        return
    conf = {}
    for line in open(hc, errors="replace"):
        m = re.match(r"^\s*([A-Z_]+)=(.*)$", line)
        if m:
            conf[m.group(1)] = m.group(2).strip().strip("'\"")
    confirm = conf.get("CONFIRM", "")
    if confirm not in ("ssh", "printer-stack"):
        problems.append("boot: /etc/kiln/health.conf CONFIRM is '%s' (ssh or printer-stack)" % confirm)
    for k, v in sorted(conf.items()):
        if k.endswith("_CMD") and v and _resolve_cmd(root, v.split()[0]) is None:
            problems.append("boot: health.conf %s runs '%s', which is not in the image" % (k, v.split()[0]))
    marker = _exists(root, "/etc/neptune/confirm-by-printer-stack")
    if os.path.isdir(os.path.join(root, "etc/neptune")) and marker != (confirm == "printer-stack"):
        problems.append("boot: /etc/neptune/confirm-by-printer-stack %s, but CONFIRM is '%s'"
                        % ("is there" if marker else "is missing", confirm))
    if confirm != "printer-stack":
        return
    helper = "/usr/libexec/kiln/printer-health"
    real = _in_root(root, helper)
    if not real or not os.path.isfile(real) or not os.access(real, os.X_OK):
        problems.append("boot: CONFIRM=printer-stack, but %s is not in the image (or not executable)" % helper)
        return
    if not py:
        problems.append("boot: CONFIRM=printer-stack, but the image has no python3 for %s" % helper)
        return
    try:
        mods = _py_imports(open(real, errors="replace").read())
    except SyntaxError as e:
        problems.append("boot: %s does not parse: %s" % (helper, e))
        return
    rc, out = _run(qemu, root, [_in_root(root, py), "-I", "-c",
                                "import %s\nprint('OK')" % ", ".join(mods or ["sys"])])
    if rc != 0 or not out.strip().endswith("OK"):
        problems.append("boot: %s's modules don't load: %s" % (helper, (out.strip().splitlines() or [rc])[-1]))
    else:
        notes.append("boot: CONFIRM=printer-stack, %s loads %d modules" % (helper, len(mods)))


if __name__ == "__main__":
    import sys
    # bitbake's library for its shell parser (BITBAKE_LIB, the kas checkout)
    sys.path.insert(0, os.environ.get("BITBAKE_LIB", "/scratch/work/bitbake/lib"))
    probs, info = check(sys.argv[1], sys.argv[2],
                        os.environ.get("KILN_ROOTFS_SMOKE_OPTIONAL", "taskset").split())
    for n in info:
        print("  " + n)
    for p in probs:
        print("FAIL " + p)
    print("rootfs-smoke: %s (%d problems)" % ("FAIL" if probs else "PASS", len(probs)))
    sys.exit(1 if probs else 0)
