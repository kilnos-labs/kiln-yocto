#!/usr/bin/env python3
"""The nightly release candidate: GitHub decides, this computer builds.

  nightly.py status   read GitHub, write what the next candidate would hold
                      ($STATUS, for the bot's /next); changes nothing else
  nightly.py tonight  the candidate now, as far as `mode` allows
  nightly.py watch    status every 5 minutes, tonight at the deadline

Nothing on GitHub can reach this computer: it asks GitHub (gh, read only).
  merged pull requests   ported onto the Kiln tree, one by one; one that
                         doesn't fit, or lacks its approval, is left out
  an open issue labelled "hold"      no candidate tonight
  a pull request labelled "hotfix"   listed; its build needs the owner's
                         approval in GitHub's environment "release"
                         (.github/workflows/approve.yml, checked here against
                         GitHub's own record of who approved)
A failed build is repeated once without the pull requests to blame, when
that is known: those of the printer whose build failed, or the only one.

Settings: ~/.config/ad5x/nightly.json (NIGHTLY_CONF), docs/nightly.md.
mode: off     tonight does nothing (the default)
      plan    ports and reports, builds nothing
      build   a trial round (release.sh --trial): nothing installed
      full    the round, the install check, then the candidate is published
"""
import datetime as dt
import fcntl
import fnmatch
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import zoneinfo

HERE = pathlib.Path(__file__).resolve().parent
CONF = pathlib.Path(os.environ.get(
    "NIGHTLY_CONF", pathlib.Path.home() / ".config/ad5x/nightly.json"))
DEFAULTS = {
    "mode": "off",
    "line": "",              # v1.4.0: the version the candidates lead to
    "since": "",             # pull requests merged before this are done
    "repo": "kilnos-labs/kiln-os",
    "branch": "development",
    "owner": "djvalic",
    "approvals_branch": "main",
    "deadline": "00:00",
    "zone": "America/Chicago",
    "kiln_tree": "",         # a Kiln clone
    "kiln_ref": "origin/master",
    "work": "",              # the night's own worktree of it
    "status": "",            # HOST:/path or /path
    "install_check": "",
}
# Shared files that need the owner's approval: heaters and motion, updates,
# starting the printer, and whatever runs outside the build's containers
RISKY = re.compile(
    r"^(klipper/|kernel|tools/|\.git|moonraker/components/|"
    r"buildroot/platform/|buildroot/patches/(shared/)?(klipper|linux|uboot)|"
    r".*(recovery|bootloader|init\.d/|update))")
STEP_PRINTER = re.compile(r"^(\S+) build\b")
APPROVAL = re.compile(r"^(?:(hotfix) #(\d+)@([0-9a-f]{40})|"
                      r"(release) (v\d+\.\d+\.\d+) from "
                      r"(v\d+\.\d+\.\d+-rc\.\d+))$")
APPROVAL_DAYS = 7


class Stop(Exception):
    """The reason there is no candidate."""


def sh(*cmd, cwd=None, check=True, env=None):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True,
                       check=False, env=env, stdin=subprocess.DEVNULL)
    if check and r.returncode:
        raise RuntimeError(f"{' '.join(map(str, cmd[:4]))}: "
                           f"{(r.stderr or r.stdout).strip()[-400:]}")
    return r


def conf():
    c = dict(DEFAULTS)
    if CONF.exists():
        c.update(json.loads(CONF.read_text()))
    if c["mode"] not in ("off", "plan", "build", "full"):
        raise SystemExit(f"nightly: mode {c['mode']!r}?")
    return c


# ---- GitHub, read only ------------------------------------------------------

class GitHub:
    def __init__(self, repo):
        self.repo = repo

    def get(self, path):
        """GET repos/REPO/PATH, every page of a list."""
        env = dict(os.environ, GH_NO_HINTS="1")
        r = sh("gh", "api", "--method", "GET", "--paginate", "--slurp",
               f"repos/{self.repo}/{path}", env=env)
        pages = json.loads(r.stdout)
        if pages and isinstance(pages[0], list):
            return [x for p in pages for x in p]
        return pages[0]

    def url(self):
        return f"https://github.com/{self.repo}"


def one_line(text, limit=140):
    """A title from GitHub, safe in a CHANGELOG line and a Discord post."""
    text = re.sub(r"[\x00-\x1f\x7f\u200b-\u200f\u202a-\u202e\u2066-\u2069]+",
                  " ", text or "")
    text = re.sub(r"[`*_<>\[\]@|\\#]", "", text)
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit - 3].rstrip() + "..."


def approvers(gh, pr):
    """Who approved the pull request as it was merged: the newest review of
    each person that is on its last commit, and who merged it."""
    state = {}
    for r in gh.get(f"pulls/{pr['number']}/reviews?per_page=100"):
        if r["state"] in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            state[(r.get("user") or {}).get("login")] = (
                r["state"], r.get("commit_id"))
    ok = {u for u, (s, c) in state.items()
          if s == "APPROVED" and c == pr["head"]["sha"]}
    if pr.get("merged_by"):
        ok.add(pr["merged_by"]["login"])
    return ok - {None}


def codeowners(text):
    """[(pattern, owners)] of a CODEOWNERS file."""
    out = []
    for line in text.splitlines():
        words = line.split("#")[0].split()
        if words:
            out.append((words[0], words[1:]))
    return out


def printer_file(path, rules):
    """Is the file a printer team's own? (The last matching rule names a
    team besides the release team.)"""
    team = False
    for pattern, owners in rules:
        p = pattern.lstrip("/")
        if pattern == "*":
            hit = True
        elif p.endswith("/"):
            n = p.count("/")
            head = "/".join(path.split("/")[:n]) + "/"
            hit = path.count("/") >= n and fnmatch.fnmatchcase(head, p)
        else:
            hit = path.count("/") == p.count("/") and \
                fnmatch.fnmatchcase(path, p)
        if hit:
            team = bool(owners) and not any(
                o.endswith("/release") for o in owners)
    return team


def missing_ok(files, ok, author, owner, rules):
    """Whose approval the pull request still lacks, or ""."""
    if author == owner:
        return ""
    shared = [f for f in files if not printer_file(f, rules)]
    risky = [f for f in shared if RISKY.match(f)]
    if risky and owner not in ok:
        return f"needs {owner}'s approval ({risky[0]})"
    if shared and not ok - {author}:
        return f"needs another maintainer's approval ({shared[0]})"
    return ""


def approvals(gh, c, now):
    """What the owner approved in the environment "release" lately. Only a
    run of approve.yml as it is on the main branch counts, and only when
    GitHub's record says that the owner approved it."""
    out = []
    try:
        runs = gh.get("actions/workflows/approve.yml/runs?event="
                      "workflow_dispatch&status=success&per_page=30")
    except RuntimeError as e:
        if "HTTP 404" in str(e):        # no such workflow: nothing approved
            return out
        raise
    for r in runs["workflow_runs"]:
        age = now - when(r["created_at"])
        m = APPROVAL.match(r.get("display_title") or "")
        if not m or age > APPROVAL_DAYS * 86400 or \
                r["head_branch"] != c["approvals_branch"] or \
                r["path"].split("@")[0] != ".github/workflows/approve.yml":
            continue
        for a in gh.get(f"actions/runs/{r['id']}/approvals"):
            if a["state"] == "approved" and \
                    a["user"]["login"] == c["owner"] and \
                    any(e["name"] == "release" for e in a["environments"]):
                out.append(m.group(0))
                break
    return out


def when(stamp):
    return dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()


def deadline(c, now):
    """The next deadline after `now` (unix time)."""
    zone = zoneinfo.ZoneInfo(c["zone"])
    h, m = map(int, c["deadline"].split(":"))
    day = dt.datetime.fromtimestamp(now, zone).date()
    while True:
        t = dt.datetime.combine(day, dt.time(h, m), zone).timestamp()
        if t > now:
            return t
        day += dt.timedelta(days=1)


# ---- the Kiln tree ----------------------------------------------------------

class Tree:
    """The night's own worktree of the Kiln repository, at kiln_ref."""

    def __init__(self, c):
        self.c, self.dir = c, pathlib.Path(c["work"])

    def git(self, *args, check=True):
        return sh("git", "-C", str(self.dir), *args, check=check)

    def out(self, *args):
        return self.git(*args).stdout.strip()

    def fresh(self):
        c = self.c
        tree = c["kiln_tree"]
        if c["kiln_ref"].startswith("origin/"):
            sh("git", "-C", tree, "fetch", "-q", "--tags", "origin",
               c["kiln_ref"][len("origin/"):])
        if not self.dir.exists():
            sh("git", "-C", tree, "worktree", "add", "-q", "--detach",
               str(self.dir), c["kiln_ref"])
        if self.out("status", "--porcelain", "--untracked-files=no"):
            raise Stop(f"{self.dir} has changes of its own")
        self.git("checkout", "-q", "-B", "nightly", c["kiln_ref"])
        self.base = self.out("rev-parse", "HEAD")
        text = self.git("show", f"{self.base}:.github/CODEOWNERS",
                        check=False).stdout
        self.rules = codeowners(text)

    def ported(self):
        """The pull requests whose merged state is in the tree already:
        {number: {commit, ...}} from the Pull-request trailers."""
        done = {}
        for line in self.out("log", "--format=%(trailers:key=Pull-request,"
                             "valueonly)", "-3000").splitlines():
            m = re.match(r"\s*#(\d+)(?:@([0-9a-f]{7,40}))?\s*$", line)
            if m:
                done.setdefault(int(m[1]), set()).add(m[2] or "")
        return done

    def port(self, pr, url):
        """Cherry-pick the pull request's own commits, authors kept. The
        reason when it doesn't fit; the tree is then as before."""
        n, merge = pr["number"], pr["merge_commit_sha"]
        before = self.out("rev-parse", "HEAD")
        r = self.git("fetch", "-q", "--no-tags", url, merge, check=False)
        if r.returncode:
            return "its merge can't be fetched"
        head = pr["head"]["sha"]
        if self.git("rev-parse", "-q", "--verify", merge + "^2",
                    check=False).returncode == 0:
            todo = self.out("rev-list", "--reverse", "--no-merges",
                            f"{merge}^1..{merge}").split()
        else:                           # squashed or rebased on GitHub
            todo = [merge]
        for sha in todo:
            r = self.git("cherry-pick", "--allow-empty",
                         "--empty=drop", sha, check=False)
            if r.returncode:
                files = self.out("diff", "--name-only", "--diff-filter=U")
                self.git("cherry-pick", "--abort", check=False)
                self.git("reset", "-q", "--hard", before)
                first = files.split("\n")[0]
                return "doesn't fit the current tree" + (
                    f" ({first})" if first else "")
        if self.out("rev-parse", "HEAD") == before:
            return "changes nothing"
        self.git("commit", "-q", "--amend", "--no-edit", "--no-verify",
                 "--trailer", f"Pull-request: #{n}@{head}")
        return ""

    def note(self, prs, owner):
        """A CHANGELOG line for each pull request that has none yet."""
        p = self.dir / "CHANGELOG.md"
        text = p.read_text()
        top = text.split("\n## Unreleased\n", 1)
        if len(top) != 2:
            raise Stop('CHANGELOG.md has no "## Unreleased"')
        section = top[1].split("\n## ", 1)[0]
        lines = []
        for pr in prs:
            if re.search(rf"#{pr['number']}\b", section):
                continue
            who = pr["user"]["login"]
            by = "" if who == owner else f" by {who}, thanks!"
            lines.append(f"- {one_line(pr['title'])} (PR #{pr['number']}"
                         f"{by})")
        if lines:
            p.write_text(top[0] + "\n## Unreleased\n\n" + "\n".join(lines) +
                         "\n" + top[1])
            self.git("commit", "-q", "--no-verify", "-m",
                     "CHANGELOG: tonight's pull requests", "CHANGELOG.md")

    def news(self):
        """Has the tree anything since the last release? (A commit that
        only changes the CHANGELOG doesn't count.)"""
        tag = self.out("describe", "--tags", "--abbrev=0",
                       "--match", "v[0-9]*")
        return bool(self.out("log", "--format=%h", f"{tag}..HEAD", "--",
                             ".", ":(exclude)CHANGELOG.md"))

    def version(self):
        line = self.c["line"]
        if not re.fullmatch(r"v\d+\.\d+\.\d+", line):
            raise Stop('no "line" in the settings (the version the '
                       "candidates lead to, v1.4.0)")
        tags = self.out("tag", "-l", line, line + "-rc.*").split()
        if line in tags:
            raise Stop(f"{line} is out already: the settings need the next "
                       '"line"')
        n = [int(m[1]) for t in tags
             if (m := re.fullmatch(re.escape(line) + r"-rc\.(\d+)", t))]
        return f"{line}-rc.{max(n, default=0) + 1}"


# ---- one night --------------------------------------------------------------

def plan(c, gh, tree, now, cut=None, drop=()):
    """Read GitHub and port what goes in. The status, and the pull requests
    that are in."""
    st = {"at": int(now), "mode": c["mode"],
          "deadline": int(deadline(c, now)), "version": "", "in": [],
          "left_out": [], "waiting": [], "hold": None, "hotfix": [],
          "approved": [], "why_not": ""}
    tree.fresh()
    st["hold"] = on_hold(gh)
    ok_runs = approvals(gh, c, now)
    st["approved"] = [a for a in ok_runs if a.startswith("release ")]
    opened = gh.get(f"pulls?state=open&base={c['branch']}&per_page=100")
    for p in opened:
        labels = {x["name"] for x in p["labels"]}
        row = {"n": p["number"], "title": one_line(p["title"]),
               "by": p["user"]["login"], "url": p["html_url"]}
        if "hotfix" in labels:
            row["approved"] = \
                f"hotfix #{p['number']}@{p['head']['sha']}" in ok_runs
            st["hotfix"].append(row)
        elif not p.get("draft"):
            st["waiting"].append(row)
    done, since = tree.ported(), when(c["since"]) if c["since"] else now
    merged = [p for p in gh.get(f"pulls?state=closed&base={c['branch']}"
                                "&sort=updated&direction=desc&per_page=100")
              if p.get("merged_at") and when(p["merged_at"]) > since and
              when(p["merged_at"]) <= (cut or now)]
    prs = []
    for p in sorted(merged, key=lambda p: p["merged_at"]):
        n, head = p["number"], p["head"]["sha"]
        if any(head.startswith(x) for x in done.get(n, ())):
            continue
        row = {"n": n, "title": one_line(p["title"]),
               "by": p["user"]["login"], "url": p["html_url"]}
        files = [f[k] for f in gh.get(f"pulls/{n}/files?per_page=100")
                 for k in ("filename", "previous_filename") if f.get(k)]
        why = "broke the build tonight" if n in drop else ""
        if not why:
            full = gh.get(f"pulls/{n}")     # merged_by is only in here
            why = missing_ok(files, approvers(gh, full), p["user"]["login"],
                             c["owner"], tree.rules)
        why = why or tree.port(p, gh.url())
        if why:
            st["left_out"].append(dict(row, why=why))
        else:
            prs.append(dict(p, files=files))
            st["in"].append(row)
    try:
        tree.note(prs, c["owner"])
        st["version"] = tree.version()
        if not tree.news():
            st["why_not"] = "nothing new since the last release"
    except Stop as e:
        st["why_not"] = str(e)
    if st["hold"]:
        st["why_not"] = f"on hold (#{st['hold']['n']})"
    return st, prs


def on_hold(gh):
    """The open issue labelled "hold", or None."""
    for i in gh.get("issues?labels=hold&state=open&per_page=100"):
        if "pull_request" not in i:
            return {"n": i["number"], "title": one_line(i["title"]),
                    "by": i["user"]["login"], "url": i["html_url"]}
    return None


def to_blame(step, prs):
    """The pull requests that broke `step` of release.sh, when it is known."""
    m = STEP_PRINTER.match(step)
    if m and m[1] not in ("AD5X", "Neptune"):
        own = [p["number"] for p in prs
               if any(m[1] in f for f in p["files"])]
        if own:
            return own
    return [prs[0]["number"]] if len(prs) == 1 else []


def release(c, version, tree):
    """scripts/release.sh for the night's tree: (passed, the step)."""
    log = pathlib.Path.home() / f".cache/kiln-release/nightly-{version}.out"
    log.parent.mkdir(parents=True, exist_ok=True)
    # an unfinished build's settings, for another commit (release.sh keeps
    # to a file it finds)
    kas = f"kas/release-{version}.yml"
    top = HERE.parent
    if (top / kas).exists() and sh("git", "-C", str(top), "log", "-1",
                                   "--format=%h", "--", kas).stdout == "":
        sh("git", "-C", str(top), "rm", "-q", "--cached", "--ignore-unmatch",
           "-f", kas)
        (top / kas).unlink()
    env = dict(os.environ, KILN_TREE=str(tree.dir), KILN_REF="nightly",
               INSTALL_CHECK=c["install_check"])
    cmd = [str(HERE / "release.sh"), version, tree.out("rev-parse", "HEAD")]
    if c["mode"] == "build":
        cmd.append("--trial")
    with open(log, "a", encoding="utf-8") as f:
        r = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, env=env,
                           stdin=subprocess.DEVNULL, check=False)
    if r.returncode == 0:
        return True, ""
    stops = re.findall(r"STOPPED: (.*)", log.read_text(errors="replace"))
    return False, stops[-1] if stops else f"release.sh ended ({log})"


def publish(c, version, tree):
    """Push the night's tree and publish the staged candidate. The tools are
    those of the tree before tonight's pull requests."""
    remote, _, branch = c["kiln_ref"].partition("/")
    tip = tree.out("ls-remote", remote, f"refs/heads/{branch}").split()[0]
    if tip != tree.base:
        raise Stop(f"{branch} moved during the build: publish {version} by "
                   "hand")
    tree.git("push", "-q", remote, f"nightly:{branch}")
    old = tree.dir.with_name(tree.dir.name + "-tools")
    if old.exists():
        tree.git("worktree", "remove", "--force", str(old))
    tree.git("worktree", "add", "-q", "--detach", str(old), tree.base)
    r = sh(str(old / "tools/kiln-build"), "publish", "--legacy", version,
           cwd=old, check=False)
    if r.returncode:
        raise Stop(f"publishing {version} failed: "
                   f"{(r.stderr or r.stdout).strip()[-300:]}")


def tonight(c, gh, tree, now, cut=None):
    """One night. The status with "result"."""
    st, prs = plan(c, gh, tree, now, cut)
    if c["mode"] == "off":
        st["why_not"] = st["why_not"] or "the nightly builds are off"
    if st["why_not"] or c["mode"] == "plan":
        st["result"] = "none"
        return st
    ok, step = release(c, st["version"], tree)
    if not ok:
        blame = to_blame(step, prs)
        st.update(result="failed", step=step, blamed=blame)
        if not blame:
            return st
        again, _ = plan(c, gh, tree, now, cut, drop=blame)
        again.update(result="failed", step=step, blamed=blame)
        if again["why_not"]:
            return again
        st = again
        ok, step = release(c, st["version"], tree)
        if not ok:
            st["step"] = step
            return st
    st["result"] = "built"
    if c["mode"] == "full":
        try:
            st["hold"] = on_hold(gh)    # set while it was building?
            if st["hold"]:
                raise Stop(f"on hold (#{st['hold']['n']})")
            publish(c, st["version"], tree)
            st["result"] = "published"
        except Stop as e:
            st["why_not"] = str(e)
    return st


def write_status(c, st):
    """$STATUS, replaced in one step. The last night's result stays in it."""
    where = c["status"]
    if not where:
        print(json.dumps(st, indent=1))
        return
    local = CONF.with_name("nightly-last.json")
    if "result" in st:
        keep = ("at", "version", "result", "step", "why_not", "blamed", "in",
                "left_out")
        local.write_text(json.dumps({k: st[k] for k in keep if k in st}))
    if local.exists():
        st = dict(st, last=json.loads(local.read_text()))
    host, sep, path = where.rpartition(":")
    q = f"'{path if sep else where}'"
    cmd = f"cat > {q}.new && mv {q}.new {q}"
    subprocess.run(["ssh", host, cmd] if sep else ["sh", "-c", cmd],
                   input=json.dumps(st), text=True, check=False)


def watch(c):
    """The loop; the settings are read again each time."""
    due = deadline(c, time.time())
    while True:
        try:
            c = conf()
            now = time.time()
            gh, tree = GitHub(c["repo"]), Tree(c)
            if now >= due and c["mode"] != "off":
                # started late (the computer was off): not hours later
                late = now - due > 3 * 3600
                cut, due = due, deadline(c, now)
                if not late:
                    write_status(c, tonight(c, gh, tree, now, cut))
                    continue
            elif now >= due:
                due = deadline(c, now)
            st, _ = plan(c, gh, tree, now)
            write_status(c, st)
        except (RuntimeError, Stop, OSError, KeyError, ValueError) as e:
            print(f"{dt.datetime.now():%F %T} nightly: {e}", flush=True)
        time.sleep(300)


def main(argv):
    if len(argv) != 2 or argv[1] not in ("status", "tonight", "watch"):
        raise SystemExit(__doc__)
    c = conf()
    if not c["kiln_tree"] or not c["work"]:
        raise SystemExit(f"nightly: {CONF} needs kiln_tree and work")
    with open(CONF.with_name("nightly.lock"), "w", encoding="utf-8") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise SystemExit("nightly: another one is running") from None
        gh, tree = GitHub(c["repo"]), Tree(c)
        if argv[1] == "watch":
            watch(c)
        elif argv[1] == "status":
            write_status(c, plan(c, gh, tree, time.time())[0])
        else:
            st = tonight(c, gh, tree, time.time())
            write_status(c, st)
            if st["result"] == "failed":
                raise SystemExit(f"nightly: {st['step']}")


if __name__ == "__main__":
    main(sys.argv)
