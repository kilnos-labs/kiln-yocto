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
- the printers' repositories at the commits in `kas/printers.yml`;
- the upstream layers at the commits in `kas/common.yml` and `kas/x2600.yml`.

`release.sh` writes all of them into `kas/release-VERSION.yml`. That file is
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

1. The change is merged in the printer's own repository. No build sees it yet.
2. A pull request here sets that repository's `commit:` in
   `kas/printers.yml` to the merged commit. The checks read the layers at the
   new commit.
3. Once it is merged, the next release that starts takes it. A release that
   is already running keeps the commits in its own kas file.

A change that needs something new in core: core's pull request first, then
the printer's, then the pin. A change in `kiln-x2600` reaches the AD5X and
the Creator 5 with one pin.

## The printers' files of kiln-os

A printer's Klipper settings, screens and patches are still in `kiln-os`.
They can move into a folder `kiln-os/` of the printer's repository, at the
same paths. The recipes go on reading one tree (`KILN_SRC`): before the
build, `scripts/kiln-assemble.sh` lays those folders over `kiln-os` with
Kiln's own `tools/printer_repos.py` and puts the result into the mirror as
one commit. It is off: `KILN_ASSEMBLE=1` turns it on for `tower-build.sh`,
and `release.sh` refuses it until its own steps know the two commits apart.
