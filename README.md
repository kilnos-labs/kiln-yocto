# kiln-yocto

The Yocto (OpenEmbedded) build of Kiln OS for the Flashforge AD5X and the
Elegoo Neptune 4 Max (and, experimental, the Flashforge Creator 5): the
distro, the board support and the images, built from one pinned commit of
the Kiln OS repository
(https://github.com/kilnos-labs/kiln-os), which holds Kiln's own code.

## Layers

- `meta-kiln`: the Kiln OS distro (`kiln`), Kiln's packages (HelixScreen too) and the
  image classes (`kiln-image`, the boot and content checks)
- `meta-kiln-rv1126`, `meta-kiln-a133`, `meta-flsun`, `meta-flsunt1`,
  `meta-flsunv400`: the FLSUN T1 Pro and the FLSUN V400's Speeder Pad:
  boards, what the two share, images, boot loaders, card images and updates
  (experimental)

The other printers' layers are in their own repositories, which the build
takes at the commits in `kas/printers.yml`:

- [kiln-x2600](https://github.com/kilnos-labs/kiln-x2600): the Ingenic X2600
  (tune, kernels, boot loader) and what Flashforge's X2600 printers share
  (start-up, the recovery OS)
- [meta-ad5x](https://github.com/kilnos-labs/meta-ad5x): the Flashforge AD5X
- [meta-creator5](https://github.com/kilnos-labs/meta-creator5): the
  Flashforge Creator 5 / 5 Pro (experimental)
- [meta-ad5m](https://github.com/kilnos-labs/meta-ad5m): the Flashforge
  Adventurer 5M and its Allwinner R528 (experimental)
- [meta-neptune4max](https://github.com/kilnos-labs/meta-neptune4max): the
  Elegoo Neptune 4 Max and its Rockchip RK3328
- [meta-snapmakeru1](https://github.com/kilnos-labs/meta-snapmakeru1): the
  Snapmaker U1 and its Rockchip RK3562 (experimental)

What a printer's layer may rely on: `docs/printer-interface.md`. How a change
there gets into a release: `docs/releases.md`.

Upstream layers (pinned in `kas/common.yml`): bitbake, openembedded-core,
meta-openembedded, meta-swupdate.

## Building

With kas (https://kas.readthedocs.io):

    kas build kas/ad5x.yml
    kas build kas/neptune4max.yml
    kas build kas/creator5.yml        # experimental
    kas build kas/snapmakeru1.yml     # experimental
    kas build kas/flsunt1.yml         # experimental
    kas build kas/flsunv400.yml       # experimental
    kas build kas/ad5m.yml            # experimental

Once the pinned kiln-os takes the printers' own files from their repositories
(commits in its `tools/printer-repos.toml`), they are laid over it between
checkout and build. The build machine's script does that; by hand, with
`WORK` as kas's work folder (`KAS_WORK_DIR`):

    scripts/kiln-overlay.sh --clean WORK/kiln-os     # an earlier build's files
    kas checkout kas/ad5m.yml
    scripts/kiln-overlay.sh WORK/kiln-os WORK        # nothing to do: says nothing
    kas build kas/ad5m.yml

`kas/common.yml`, with `kas/printers.yml`, pins every layer and the Kiln OS
commit (on branch `development` of https://github.com/kilnos-labs/kiln-os). Its
`10-tower` section is the build machine's: folders under `/scratch`
(`DL_DIR`, `SSTATE_DIR`, `TMPDIR`, `KILN_SRC` = kas's checkout of
`kiln-os`) and its hash server (`BB_HASHSERVE`). Elsewhere, override that
section in a kas file of your own after the machine's, with your folders
and your own hash server or no `BB_HASHSERVE`. The release kas files
(`kas/release-rc6.yml`) and `kas/master-check.yml` pin the build
machine's own Kiln commits; the public tree of a release is its tag in
the Kiln OS repository (`v1.3.0-rc6`). `scripts/rc-release.sh` makes
a release's files from these builds with Kiln's own `tools/release.sh`
(see its header); `scripts/legal-info.py` makes the licences file and the
source archives from OE's archiver (`kas/legal-info.yml`).

A release from one Kiln commit, tested and staged by one command:
`docs/releases.md`.

## Licence

GPL-3.0-or-later, see [LICENSE](LICENSE), the same as Kiln OS. Upstream
layers, recipes and patches keep their own licences; every package in the
images is listed with its licence and source in a release's
`kiln-os-<version>-licenses.tar.gz`. The images contain no Flashforge
files.
