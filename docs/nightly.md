# The nightly release candidate

`scripts/nightly.py` builds one release candidate a night from what was
merged on GitHub by the deadline. GitHub holds the decisions, this computer
asks for them; nothing on GitHub can start anything here.

| On GitHub | What it does |
|---|---|
| A pull request merged into `development` before the deadline | goes into tonight's candidate |
| An open issue with the label `hold` | no candidate tonight, and none published if it was building already |
| A pull request with the label `hotfix` | the bot tells the owner; the build needs an approval |
| An approved run of `approve.yml` | the owner's yes to a hotfix or a stable release |

`nightly.py watch` reads GitHub every 5 minutes, writes the status for the
bot, and at the deadline (midnight US Central) does this:

1. The night's worktree starts from Kiln's `master`.
2. Each merged pull request is cherry-picked, authors kept, with a
   `Pull-request:` trailer and a CHANGELOG line (its title). One that doesn't
   fit is left out whole; so is one without its approval (below).
3. No change since the last release: no build.
4. `scripts/release.sh`: all tests, all printers, the install check.
5. It failed: once more without the pull requests to blame, when that is
   known (the printer whose build failed, or the night's only one). Else it
   stops and somebody has to look.
6. It passed: `master` moves on to the night's tree, and the candidate is
   published. Not when somebody pushed to `master` meanwhile.

**Approval.** A printer's own files (its team in `.github/CODEOWNERS`) need
none. Shared files need another person's approval of the last commit, or
another person's merge. Shared files of heaters, motion, updates, starting
the printer and the release tools (`RISKY`) need the owner's.

**By hand:** a hotfix (the last stable release and that one change) and a
stable release. The status says what was approved; somebody then starts
`release.sh` for it.

## Settings

`~/.config/ad5x/nightly.json`; without it nothing happens.

```json
{
  "mode": "off",
  "line": "v1.4.0",
  "since": "2027-01-01T00:00:00Z",
  "kiln_tree": "/home/USER/kiln",
  "work": "/home/USER/.cache/kiln-tmp/nightly-kiln",
  "status": "BUILDHOST:/mnt/scratch/kiln-yocto/progress/nightly.json",
  "install_check": "/home/USER/rc-install-check.sh"
}
```

- `mode`: `off`; `plan` (reports what it would build); `build` (a trial
  round, nothing installed or published); `full`.
- `line`: the version the candidates lead to. After that release is out,
  the next one goes here.
- `since`: pull requests merged before this were ported by hand.

Switch it on in steps: `plan` for some nights, then `build`, then `full`.
Tests: `python3 check/test_nightly.py`.
