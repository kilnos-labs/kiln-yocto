# Releases

One command makes and tests a release, and stops at the first failure:

    KILN_TREE=~/kiln-os scripts/release.sh VERSION COMMIT

It publishes nothing. `--trial` stops before the printers and stages under
another name; `--from STEP` goes on in the last round after a fix that did
not change the Kiln commit. The steps are described in `scripts/release.sh`.

1. **Source tests** (`scripts/kiln-tests.sh gate`): every Kiln test that
   needs no image, several at once. The builds start once all but the four
   longest have passed.
2. **Builds**: the AD5X, then the Neptune 4 Max, then each printer of
   `scripts/printers.sh` (the Creator 5, the Snapmaker U1, the FLSUN T1 Pro
   and V400, the Adventurer 5M). No test starts their images: only the
   version, printer, size, recovery OS and content are checked.
3. **Image tests** in `kiln-testbuild`, at the same time as the Neptune's
   QEMU test and the stage.
4. **Checks**: the staged files are the tested images. Then the install
   check on real printers.

The test list is Kiln's own (`tools/autobuild.sh`, `tools/tests.list`): a new
test there joins by itself, before the build. One that needs an image is
named in `IMAGE_STEPS` in `scripts/kiln-steps.sh`.

## Rules

- **The Kiln commit is frozen** when the command starts. A later change waits
  for the next release or starts the release again.
- **The base (openembedded-core, bitbake, meta-openembedded) is updated only
  right after a release**, never on the way to one. Almost every package is
  then built again: v1.3.1-rc3's first AD5X build ran 5,417 tasks in 3,670 s,
  and the next one, with the base unchanged, 68 tasks in 251 s. Build all
  printers once that night, so the release after it finds the results in
  sstate.
- One test round at a time: some of Kiln's tests use fixed folders in `/tmp`.

## Where a release's files come from

- `kiln-os` at the commit given to `release.sh`;
- the printers' repositories at the commits that `tools/printer-repos.toml`
  in that kiln-os commit names;
- the upstream layers at the commits in `kas/common.yml` and `kas/x2600.yml`.

**The printers' commits have one source: kiln-os.** `kas/printers.yml` is a
copy, because kas can't read that file. Update the copy with

    git -C ~/kiln-os show COMMIT:tools/printer-repos.toml | scripts/pins.py --write -

and commit it before a release. `release.sh`, `tower-build.sh` and the pull
request check compare the two and stop at any difference. A repository
without a `commit` in kiln-os is not compared: its files are still in
kiln-os, and the commit in `kas/printers.yml` only gives its layers.

`release.sh` writes all commits into `kas/release-VERSION.yml`. That file is
what the release is built from: a pin that moves later doesn't change it, and
each job stops when a checkout isn't the commit named there. Each printer
repository is published with the release's sources, as `kiln-yocto` is.

Before a build starts, `tower-build.sh` brings each pinned commit into a bare
mirror on the build machine, from a local clone (`KILN_REPOS=FOLDER`, with
`FOLDER/meta-ad5x` and so on) or from GitHub without a login. The container
reads the mirrors only.

To build an old release again, check out the `kiln-yocto` commit that its
`yocto-build.txt` names (in the licences file), with its
`kas/release-VERSION.yml`:

    scripts/tower-build.sh build kas/ad5x.yml:kas/release-VERSION.yml

Releases before v1.3.1 need that commit for another reason too: their printer
layers were folders of `kiln-yocto`.

## A maintainer's change

1. The change is merged to `main` in the printer's own repository. No build
   sees it yet.
2. A pull request on kiln-os sets that repository's `commit` in
   `tools/printer-repos.toml` to the merged commit.
3. The next release that starts takes it, once `kas/printers.yml` has the
   same commit (`scripts/pins.py --write`). A release that is already running
   keeps the commits in its own kas file.

On GitHub the copy moves together with the kiln-os commit in
`kas/common.yml`, in one pull request: the check compares those two.

A change that needs something new in core: core's pull request first, then
the printer's, then the pin. A change in `kiln-x2600` reaches the AD5X and
the Creator 5 with one pin.

A pin that goes back to an older commit stops a release, unless
`KILN_PIN_BACK="meta-ad5x"` (names with spaces between) says it is meant.

## The printers' files of kiln-os

A printer's Klipper settings, screens and patches are in the folder
`kiln-os/` of its repository, at kiln-os's own paths. The recipes read one
tree (`KILN_SRC`), so those folders are laid over the kiln-os checkout before
a build, by Kiln's own `tools/printer_repos.py`:

- `scripts/kas-run.sh` does it in the build container, after kas has checked
  the repositories out and before the command runs;
- the source tests, the image tests and the stage make their own copies of
  kiln-os and do the same there (`scripts/kiln-overlay.sh`).

The files are not committed to the checkout. Its HEAD stays the kiln-os
commit of the release, and so do `/etc/kiln-version`, `manifest.txt` and the
dates taken from it. Dates in boot files come from `boot-date` files beside
their sources (kiln-os, `docs/devices.md`), not from any history.

Nothing of this runs for a kiln-os commit whose `tools/printer-repos.toml`
names no commit, or that has no such file (v1.3.1 and before).

## The same images again

    KILN_TREE=~/kiln-os scripts/prove-same.sh v1.3.1

builds a published release again as a trial and compares every image in it
with the published one. For a change that must not change any image, such as
moving layers to other repositories. `--check` runs its guards only.

Not for two different kiln-os commits: an image names its commit and the
commit's date, so those always differ.
