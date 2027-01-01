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
