#!/usr/bin/env python3
"""scripts/nightly.py with made-up repositories and a made-up GitHub: what
goes in, what is left out and why, versions, deadlines, approvals, holds, a
broken build. No network, no build."""
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location(
    "nightly", HERE.parent / "scripts/nightly.py")
N = importlib.util.module_from_spec(spec)
spec.loader.exec_module(N)

NOW = N.when("2027-01-12T05:00:00Z")          # 11 PM in Chicago on Jan 11
OWNERS = """*  @k/release
/klipper/creator5/  @k/creator5
/buildroot/configs/creator5_*  @k/creator5
/.github/  @k/release
"""


class FakeGitHub:
    def __init__(self, url):
        self.u, self.prs, self.issues, self.runs = url, {}, [], []

    def url(self):
        return self.u

    def get(self, path):
        q = path.split("?")[0]
        if q == "issues":
            return self.issues
        if q == "pulls":
            want = "open" if "state=open" in path else "closed"
            return [p for p in self.prs.values() if p["state"] == want]
        if q.startswith("actions/workflows"):
            if self.runs is None:
                raise RuntimeError("gh: Not Found (HTTP 404)")
            return {"workflow_runs": self.runs}
        if q.startswith("actions/runs"):
            return next(r["_approvals"] for r in self.runs
                        if str(r["id"]) == q.split("/")[2])
        p = self.prs[int(q.split("/")[1])]
        if q.endswith("/files"):
            return [{"filename": f} for f in p["_files"]]
        if q.endswith("/reviews"):
            return p["_reviews"]
        return p


class Nightly(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.t = pathlib.Path(t.name)
        for k in ("AUTHOR", "COMMITTER"):
            os.environ[f"GIT_{k}_NAME"] = "o"
            os.environ[f"GIT_{k}_EMAIL"] = "o@example.org"
        self.kiln, self.pub = self.t / "kiln", self.t / "pub"
        base = {"klipper/heaters.py": "1\n2\n3\n", "docs/a.md": "a\n",
                "klipper/creator5/x.cfg": "x\n", ".github/CODEOWNERS": OWNERS}
        for repo, extra in ((self.pub, {}), (self.kiln, {
                "CHANGELOG.md": "# Changelog\n\n## Unreleased\n\n"
                                "- **Old** (PR #3)\n\n## v1.3.1 (x)\n"})):
            repo.mkdir()
            self.git(repo, "init", "-q", "-b", "master")
            self.write(repo, {**base, **extra})
            self.git(repo, "commit", "-qm", "base")
        self.git(self.kiln, "tag", "v1.3.1")
        self.gh = FakeGitHub(str(self.pub))
        self.c = dict(N.DEFAULTS, mode="full", line="v1.4.0",
                      since="2027-01-01T00:00:00Z", kiln_tree=str(self.kiln),
                      kiln_ref="master", work=str(self.t / "work"))
        self.tree = N.Tree(self.c)

    def git(self, repo, *a, **env):
        return subprocess.run(["git", "-C", str(repo), *a], check=True,
                              capture_output=True, text=True,
                              env={**os.environ, **env}).stdout.strip()

    def write(self, repo, files):
        for f, text in files.items():
            (repo / f).parent.mkdir(parents=True, exist_ok=True)
            (repo / f).write_text(text)
        self.git(repo, "add", "-A")

    def pr(self, n, files, user="ann", merged="2027-01-11T20:00:00Z",
           approved=(), by="ann", title=None, labels=(), stale=False):
        """A merged (or open) pull request with one commit by `user`."""
        g = self.git
        g(self.pub, "checkout", "-qb", f"pr{n}", "master")
        self.write(self.pub, files)
        g(self.pub, "commit", "-qm", f"change {n}", GIT_AUTHOR_NAME=user,
          GIT_AUTHOR_EMAIL=f"{user}@example.org")
        head = g(self.pub, "rev-parse", "HEAD")
        g(self.pub, "checkout", "-q", "master")
        merge = None
        if merged:
            g(self.pub, "merge", "-q", "--no-ff", "-X", "theirs", "-m",
              f"Merge {n}", f"pr{n}")
            merge = g(self.pub, "rev-parse", "HEAD")
        self.gh.prs[n] = {
            "number": n, "title": title or f"Title {n}", "user":
            {"login": user}, "head": {"sha": head}, "html_url": f"u/{n}",
            "state": "closed" if merged else "open", "merged_at": merged,
            "merge_commit_sha": merge, "merged_by": {"login": by},
            "labels": [{"name": x} for x in labels], "_files": list(files),
            "_reviews": [{"state": "APPROVED", "user": {"login": a},
                          "commit_id": "0" * 40 if stale else head}
                         for a in approved]}
        return head

    def plan(self, **k):
        return N.plan(self.c, self.gh, self.tree, NOW, **k)[0]

    def ins(self, st):
        return [r["n"] for r in st["in"]], \
            {r["n"]: r["why"] for r in st["left_out"]}

    def test_ports_with_author_trailer_and_changelog(self):
        head = self.pr(10, {"klipper/creator5/x.cfg": "y\n"},
                       title="Creator 5: `x` @everyone <@1>\nis *y*")
        st = self.plan()
        self.assertEqual(self.ins(st), ([10], {}))
        self.assertEqual(st["version"], "v1.4.0-rc.1")
        self.assertEqual(st["why_not"], "")
        log = self.git(self.t / "work", "log", "-2", "--format=%an|%B")
        self.assertIn("ann|change 10", log)
        self.assertIn(f"Pull-request: #10@{head}", log)
        text = (self.t / "work/CHANGELOG.md").read_text()
        self.assertIn("## Unreleased\n\n- Creator 5: x everyone 1 is y "
                      "(PR #10 by ann, thanks!)\n\n- **Old** (PR #3)", text)
        # the same again: the tree starts from its branch each time
        self.assertEqual(self.ins(self.plan())[0], [10])
        # once it is on the branch it isn't ported again
        self.git(self.kiln, "merge", "-q", "--ff-only", "nightly")
        self.assertEqual(self.ins(self.plan()), ([], {}))

    def test_whose_approval(self):
        mine = {"klipper/creator5/x.cfg": "z\n"}
        self.pr(1, mine)                                     # own printer
        self.pr(2, {"docs/a.md": "b\n"})                     # shared, none
        self.pr(3, {"docs/b.md": "b\n"}, approved=["bob"])
        self.pr(4, {"klipper/heaters.py": "9\n"}, approved=["bob"])
        self.pr(5, {"klipper/h2.py": "9\n"}, approved=["djvalic"])
        self.pr(6, {"klipper/h3.py": "9\n"}, approved=["djvalic"], stale=True)
        self.pr(7, {"tools/creator5/a.sh": "9\n"}, by="djvalic")
        self.pr(8, {"docs/c.md": "9\n"}, approved=["ann"])   # own approval
        self.pr(9, {"klipper/h4.py": "9\n"}, user="djvalic", by="djvalic")
        good, bad = self.ins(self.plan())
        self.assertEqual(good, [1, 3, 5, 7, 9])
        self.assertIn("another maintainer", bad[2])
        self.assertIn("djvalic's approval (klipper/heaters.py)", bad[4])
        self.assertIn("djvalic's approval", bad[6])
        self.assertIn("another maintainer", bad[8])

    def test_conflict_is_left_out_whole(self):
        self.git(self.kiln, "checkout", "-q", "master")
        self.write(self.kiln, {"klipper/creator5/x.cfg": "ours\n"})
        self.git(self.kiln, "commit", "-qm", "ours")
        self.pr(1, {"klipper/creator5/x.cfg": "theirs\n",
                    "klipper/creator5/new": "n\n"})
        self.pr(2, {"klipper/creator5/other": "n\n"})
        good, bad = self.ins(self.plan())
        self.assertEqual(good, [2])
        self.assertIn("doesn't fit", bad[1])
        self.assertIn("x.cfg", bad[1])
        self.assertFalse((self.t / "work/klipper/creator5/new").exists())
        self.assertEqual(self.git(self.t / "work", "status", "--porcelain"),
                         "")

    def test_deadline(self):
        self.pr(1, {"klipper/creator5/a": "a\n"},
                merged="2027-01-12T05:59:00Z")
        self.pr(2, {"klipper/creator5/b": "b\n"},
                merged="2027-01-12T06:01:00Z")
        due = N.deadline(self.c, NOW)
        self.assertEqual(due, N.when("2027-01-12T06:00:00Z"))
        st = N.plan(self.c, self.gh, self.tree, due + 300, cut=due)[0]
        self.assertEqual(self.ins(st)[0], [1])
        # summer time
        self.assertEqual(N.deadline(self.c, N.when("2027-07-01T00:00:00Z")),
                         N.when("2027-07-01T05:00:00Z"))
        self.assertEqual(N.deadline(self.c, due) - due, 86400)

    def test_versions(self):
        for tag, want in (("v1.4.0-rc.9", "v1.4.0-rc.10"),
                          ("v1.4.0-rc.10", "v1.4.0-rc.11")):
            self.git(self.kiln, "tag", tag)
            self.assertEqual(self.plan()["version"], want)
        self.assertIn("nothing new", self.plan()["why_not"])
        self.git(self.kiln, "tag", "v1.4.0")
        self.assertIn("out already", self.plan()["why_not"])

    def test_hold(self):
        self.pr(1, {"klipper/creator5/a": "a\n"})
        self.gh.issues = [{"number": 7, "title": "wait", "html_url": "u",
                           "user": {"login": "bob"}, "pull_request": {}}]
        self.assertIsNone(self.plan()["hold"])
        del self.gh.issues[0]["pull_request"]
        st = self.night([])
        self.assertEqual((st["result"], st["why_not"]),
                         ("none", "on hold (#7)"))

    def approval(self, **k):
        r = {"id": 5, "created_at": "2027-01-12T04:00:00Z", "display_title":
             "x", "head_branch": "main", "path":
             ".github/workflows/approve.yml", "_approvals": [{
                 "state": "approved", "user": {"login": "djvalic"},
                 "environments": [{"name": "release"}]}]}
        r.update(k)
        self.gh.runs = [r]

    def test_hotfix_approval(self):
        head = self.pr(1, {"docs/x": "a\n"}, merged=None, labels=["hotfix"])
        self.pr(2, {"docs/y": "a\n"}, merged=None)
        good = f"hotfix #1@{head}"
        other = [{"state": "approved", "user": {"login": "ann"},
                  "environments": [{"name": "release"}]}]
        for k, want in (({}, True), ({"_approvals": other}, False),
                        ({"_approvals": []}, False),
                        ({"head_branch": "ann-1"}, False),
                        ({"path": ".github/workflows/x.yml"}, False),
                        ({"created_at": "2027-01-02T00:00:00Z"}, False),
                        ({"display_title": f"hotfix #1@{'0' * 40}"}, False)):
            self.approval(**{"display_title": good, **k})
            st = self.plan()
            self.assertEqual(st["hotfix"][0]["approved"], want, k)
        self.assertEqual([r["n"] for r in st["waiting"]], [2])
        self.gh.runs = None                     # no such workflow yet
        self.assertFalse(self.plan()["hotfix"][0]["approved"])

    def night(self, results, publish=None):
        """tonight() with made-up build results: [(ok, step), ...]"""
        built, self.published = [], []
        old = N.release, N.publish

        def rel(_c, v, tree):
            built.append((v, tree.out("log", "--format=%s", "v1.3.1..")))
            return results[len(built) - 1]
        N.release = rel
        N.publish = publish or (lambda c, v, t: self.published.append(v))
        try:
            st = N.tonight(self.c, self.gh, self.tree, NOW)
        finally:
            N.release, N.publish = old
        self.built = built
        return st

    def test_a_good_night(self):
        self.pr(1, {"klipper/creator5/a": "a\n"})
        st = self.night([(True, "")])
        self.assertEqual(st["result"], "published")
        self.assertEqual(self.published, ["v1.4.0-rc.1"])
        self.c["mode"] = "build"
        self.assertEqual(self.night([(True, "")])["result"], "built")
        self.assertEqual(self.published, [])
        for mode in ("off", "plan"):
            self.c["mode"] = mode
            self.assertEqual(self.night([])["result"], "none")

    def test_a_hold_during_the_build(self):
        self.pr(1, {"klipper/creator5/a": "a\n"})
        real = self.gh.get
        calls = []

        def get(path):
            if path.startswith("issues"):
                calls.append(1)
                return [] if len(calls) == 1 else [{
                    "number": 7, "title": "w", "html_url": "u",
                    "user": {"login": "bob"}}]
            return real(path)
        self.gh.get = get
        st = self.night([(True, "")])
        self.assertEqual((st["result"], st["why_not"], self.published),
                         ("built", "on hold (#7)", []))

    def test_a_broken_printer_goes_on_without_it(self):
        self.pr(1, {"klipper/creator5/a": "a\n"})
        self.pr(2, {"docs/z": "a\n"}, approved=["bob"])
        st = self.night([(False, "creator5 build (/x.log)"), (True, "")])
        self.assertEqual(st["result"], "published")
        self.assertEqual(self.ins(st), ([2], {1: "broke the build tonight"}))
        self.assertIn("change 1", self.built[0][1])
        self.assertNotIn("change 1", self.built[1][1])
        # twice at most
        st = self.night([(False, "creator5 build"), (False, "gate")])
        self.assertEqual((st["result"], st["step"]), ("failed", "gate"))

    def test_a_broken_test(self):
        self.pr(1, {"klipper/creator5/a": "a\n"})
        self.pr(2, {"docs/z": "a\n"}, approved=["bob"])
        st = self.night([(False, "gate")])          # which one? not known
        self.assertEqual((st["result"], st["blamed"]), ("failed", []))
        del self.gh.prs[2]                          # the only one: nothing
        st = self.night([(False, "gate")])          # is left to build
        self.assertEqual((st["result"], st["blamed"], len(self.built)),
                         ("failed", [1], 1))

    def test_publish(self):
        """The branch moves on with the night's tree; not when somebody
        pushed meanwhile; the tools are the old ones."""
        up = self.t / "up.git"
        self.git(self.kiln, "clone", "-q", "--bare", str(self.kiln), str(up))
        self.git(self.kiln, "remote", "add", "origin", str(up))
        self.write(self.kiln, {"tools/kiln-build":
                               f"#!/bin/sh\necho old \"$@\" > {self.t}/ran\n"})
        (self.kiln / "tools/kiln-build").chmod(0o755)
        self.git(self.kiln, "add", "-A")
        self.git(self.kiln, "commit", "-qm", "tools")
        self.git(self.kiln, "push", "-q", "origin", "master")
        self.c["kiln_ref"] = "origin/master"
        self.pr(1, {"tools/kiln-build": "#!/bin/sh\necho new\n"},
                by="djvalic")
        self.pr(2, {"klipper/creator5/a": "a\n"})
        del self.gh.prs[1]
        N.plan(self.c, self.gh, self.tree, NOW)
        N.publish(self.c, "v1.4.0-rc.1", self.tree)
        self.assertEqual((self.t / "ran").read_text(),
                         "old publish --legacy v1.4.0-rc.1\n")
        self.assertEqual(self.git(up, "rev-parse", "master"),
                         self.tree.out("rev-parse", "HEAD"))
        with self.assertRaisesRegex(N.Stop, "moved during the build"):
            N.publish(self.c, "v1.4.0-rc.1", self.tree)

    def test_status_file(self):
        N.CONF = self.t / "nightly.json"
        out = self.t / "st.json"
        self.c["status"] = str(out)
        N.write_status(self.c, {"at": 1, "result": "failed", "step": "gate"})
        N.write_status(self.c, {"at": 2})
        st = json.loads(out.read_text())
        self.assertEqual((st["at"], st["last"]["step"]), (2, "gate"))


if __name__ == "__main__":
    unittest.main()
