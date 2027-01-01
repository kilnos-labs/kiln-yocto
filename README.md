# kiln-yocto

The Yocto (OpenEmbedded) build of Kiln OS for the Flashforge AD5X and the
Elegoo Neptune 4 Max (and, experimental, the Flashforge Creator 5): the
distro, the board support and the images, built from one pinned commit of
the Kiln OS repository
(https://github.com/kilnos-labs/kiln-os), which holds Kiln's own code.

## Layers

- `meta-kiln`: the Kiln OS distro (`kiln`), Kiln's packages (HelixScreen too) and the
  image classes (`kiln-image`, the boot and content checks)
- `meta-kiln-x2600`: the Ingenic X2600: tune, kernels, boot loader, and
  the tune's packages set as on Buildroot
- `meta-flashforge-x2600`: what Flashforge's X2600 printers share (start-up,
  the recovery OS)
- `meta-ad5x`: the AD5X: machine, images (main and recovery), its own
  start-up and boards' firmware
- `meta-creator5`: the Creator 5 / 5 Pro: machine, images (main and
  recovery), its boards' Klipper firmware and its USB Ethernet firmware
  (experimental: `kas/creator5.yml`)
- `meta-kiln-r528`, `meta-ad5m`: the Flashforge Adventurer 5M: the
  Allwinner R528's tune and what the maker's 5.4 kernel needs, machine and
  image (a tar and the install and update files; no kernel, experimental:
  `kas/ad5m.yml`)
- `meta-kiln-rk3328`, `meta-neptune4max`: the Neptune 4 Max's board, images
  and eMMC image

- `meta-kiln-rv1126`, `meta-kiln-a133`, `meta-flsun`, `meta-flsunt1`,
  `meta-flsunv400`: the FLSUN T1 Pro and the FLSUN V400's Speeder Pad:
  boards, what the two share, images, boot loaders, card images and updates
  (experimental)

Upstream layers (pinned in `kas/common.yml`): bitbake, openembedded-core,
meta-openembedded, meta-swupdate.

## Building

With kas (https://kas.readthedocs.io):

    kas build kas/ad5x.yml
    kas build kas/neptune4max.yml
    kas build kas/creator5.yml        # experimental
    kas build kas/flsunt1.yml         # experimental
    kas build kas/flsunv400.yml       # experimental
    kas build kas/ad5m.yml            # experimental

`kas/common.yml` pins every layer and the Kiln OS commit (the v1.3.1-rc3
tag on branch `development` of https://github.com/kilnos-labs/kiln-os). Its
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
