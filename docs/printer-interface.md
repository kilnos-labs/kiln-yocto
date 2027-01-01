# Printer interface

The contract between Kiln's core layer, the SoC and family layers, and the
printer layers. It is what a printer layer may rely on, and what it has to
provide, once each printer lives in a repository of its own (issue #1).
Anything in core that this file doesn't name is internal: a printer that
needs more asks for it in core instead of bbappending core's recipes.

Interface version: **1** (`LAYERVERSION_kiln = "1"`, `LAYERVERSION_kilnx2600 = "1"`).

Status: the layers follow this file and `check/layer-scope.py` reports
nothing. They are all still in this repository; the repositories split
next, each layer moving with its history.

## Repositories and maintainers

| Repository | Holds | Maintainers |
|---|---|---|
| `kiln-yocto` (core) | `meta-kiln` (distro `kiln`, Kiln's apps, classes), the shared kas files, the checks, the release tooling | djvalic |
| `kiln-x2600` | `meta-kiln-x2600` (SoC: tune, kernels, SPL and U-Boot, chainload) and `meta-flashforge-x2600` (family: what the Flashforge X2600 printers share) | djvalic, jolting |
| `meta-ad5x` | the Flashforge AD5X: the reference printer that core changes are checked against | djvalic |
| `meta-neptune4max` | the Elegoo Neptune 4 Max (with display-connector and the ZNP-K1 board files until a second Neptune model) | djvalic |
| `meta-creator5` | the Flashforge Creator 5 / 5 Pro | jolting |
| `meta-ad5m` | the Flashforge Adventurer 5M, with `meta-kiln-r528` (SoC) | DIEHARDave |
| FLSUN | in `kiln-yocto` for now: `meta-kiln-rv1126`, `meta-kiln-a133` (SoCs), `meta-flsun` (what the FLSUN printers share), `meta-flsunt1` (T1 Pro), `meta-flsunv400`; a repository of their own is the FLSUN maintainers' call | DIEHARDave, djvalic |

Every printer repository is GPL like kiln-os, carries no vendor files, and
builds its firmware from source. The Neptune's boot loader still packs
Rockchip's rkbin binaries (accepted for the Neptune and the FLSUN T1 only,
each in its own kas file, fetched at a pinned commit and never stored in a
repository, until a source-built replacement works on that SoC);
a source-built TPL and TF-A replaces them once tested on a printer.
`meta-kiln-rk3328` stays in core until a second RK3328 printer or another
decision.

## Levels

Dependencies point down only.

| Level | Layers | Depends on |
|---|---|---|
| core | `meta-kiln` | oe-core, meta-openembedded |
| SoC | `meta-kiln-x2600`, `meta-kiln-rk3328`, `meta-kiln-rv1126`, `meta-kiln-a133`, `meta-kiln-rk3562`, `meta-kiln-r528` | core |
| family | `meta-flashforge-x2600` | core and its SoC layer, when all its printers share one SoC; core only, when they don't (`meta-flsun`: RV1126 and A133) |
| printer | `meta-ad5x`, `meta-creator5`, `meta-neptune4max`, `meta-flsunt1`, `meta-flsunv400`, `meta-snapmakeru1`, `meta-ad5m` | core, its SoC layer, its family layer if any |

A printer repository never depends on another printer's. A file two
printers need moves down a level (family, SoC or core).

## Override names by level

| Level | May use | Must not use |
|---|---|---|
| core | none | machine, SoC or family overrides; `COMPATIBLE_MACHINE`; comparisons with a machine name |
| SoC | its own SoC override (`:x2600`, `:rk3328`, `:r528`, set by `MACHINEOVERRIDES` in its machine include) | machine names |
| family | its family override (`:ffx2600`, set by `conf/machine/include/flashforge-x2600.inc`) and its SoC's | machine names |
| printer | its own machine (`:ad5x`, `:creator5`, `:neptune4max`, `:ad5m`) | another printer's machine; SoC or family overrides (a value every printer of the SoC needs goes once into the SoC or family layer) |

The same holds for `COMPATIBLE_MACHINE` values and for Python or shell code
that compares a value with a machine name (`d.getVar('KILN_KERNEL_BOARD') ==
'creator5'`): the machine conf supplies the value, the SoC recipe only uses
or checks it.

The more specific name wins: SoC, then family, then printer. BitBake takes
the rightmost override of `MACHINEOVERRIDES`, and each include prepends its
own, so a family include prepends its override **before** it requires the
SoC's include (`x2600:ffx2600:ad5x`). A family with several SoCs can't
require one: its include only prepends the family's override, and the
machine conf requires the family's include first, then the SoC's
(`flsun.inc`, then `rv1126.inc`: `rv1126:flsun:flsunt1`).

**Same tune.** A recipe whose package arch is the tune's (or `allarch`, or
native) has one signature for every machine that builds it. So a printer
layer doesn't bbappend such a recipe with its own values: they go once into
the SoC layer, every line under its override (`meta-kiln-x2600`'s
wpa-supplicant, sqlite3, glibc and e2fsprogs bbappends), or a small
`MACHINE_ARCH` recipe of the printer's does its part (`kiln-firmware-ap6212`
stages the Neptune's Wi-Fi firmware for its kernel; `linux-firmware` stays as
it is). A recipe whose
output depends on the printer sets `PACKAGE_ARCH = "${MACHINE_ARCH}"`, in
the layer that owns it, for every printer.

A printer whose kernel needs older kernel headers than the others of its
tune (glibc doesn't start on a kernel older than its headers) gets a tune
name of its own: the same flags, another `TUNE_PKGARCH`, so its packages
never mix with theirs (a printer on a 5.4 kernel, below glibc's
`OLDEST_KERNEL`).

Installed names stay as they are in 1.x (`/usr/lib/ad5x`, `S##ad5x-*`,
recipe and package names): renaming them is not part of this interface.

## What a printer layer provides

`conf/layer.conf`:
- `BBFILE_COLLECTIONS` named after the machine (`ad5x`), `BBFILE_PRIORITY` 10;
- `LAYERVERSION_<machine>`, `LAYERSERIES_COMPAT_<machine> = "wrynose"`;
- `LAYERDEPENDS_<machine>` with exact versions of core and its SoC and
  family layers (see [LAYERVERSION](#layerversion)).

`conf/machine/<machine>.conf`:
- `require` of the family include
  (`conf/machine/include/flashforge-x2600.inc`, which requires `x2600.inc`
  and sets what those printers share: users, slot file, consoles, BusyBox
  fragment, SWUpdate version), or of the SoC include where there is no
  family (`conf/machine/include/rk3328.inc`);
- `KILN_PRINTER`: the printer's folder in kiln-os (`buildroot/board/<printer>`,
  `klipper/<printer>`);
- users: `KILN_KLIPPER_UID`, `KILN_KLIPPER_GID`, and `USERADD_UID_TABLES` /
  `USERADD_GID_TABLES` when the printer's ids aren't core's default tables
  (`meta-kiln/files/kiln-passwd`, klipper 1000:1000);
- the image: `IMAGE_FSTYPES`, `KILN_SLOT_FSTYPE` (the image file the slot
  check reads), `KILN_SLOT_MAX_BYTES` when the slot differs from the SoC's
  default (X2600: 100 MiB);
- `KILN_BUSYBOX_FRAGMENTS` with `?=` (the multiconfig file is parsed first
  and sets the recovery's own);
- consoles: `SERIAL_CONSOLES`, `USE_VT`;
- `KILN_RM_WORK_EXCLUDE +=` its recipes whose work folders stay after a
  build;
- kernel and boot loader values: X2600 `KILN_KERNEL_BOARD`,
  `KILN_KERNEL_TAG`, `KILN_KERNEL_FRAGMENTS`, `KILN_KERNEL_DTS`,
  `KILN_UBOOT_BOARD`, and `KILN_MAINLINE_BOARD` for a printer with a
  mainline device tree (`require` `ad5x-kernel.inc`,
  `ad5x-bootloader.inc`). They have no default: a kernel or boot loader
  recipe without its board is skipped, and says so. RK3328
  `PREFERRED_PROVIDER_virtual/kernel`,
  `KERNEL_DEVICETREE` and the printer's own kernel and U-Boot recipes.

`conf/multiconfig/<machine>-recovery.conf` (see [Multiconfig names](#multiconfig-names)):
`TMPDIR = "${KILN_RECOVERY_TMPDIR}"`, `KILN_VARIANT = "recovery"`, the
recovery's BusyBox fragments and package choices. The Flashforge X2600
printers `require conf/multiconfig/flashforge-x2600-recovery.inc`, which has
all of it.

Recipes, all with `COMPATIBLE_MACHINE = "<machine>"` or under `:<machine>`:
- `kiln-image-<machine>` (`inherit kiln-image`) and
  `kiln-image-<machine>-recovery`;
- the printer's system recipe (`<machine>-system`: device.toml, overlay,
  init scripts), its MCU firmware, and its boot files;
- bbappends of core, SoC or family recipes only for `MACHINE_ARCH` recipes,
  under `:<machine>` (klipper, [HelixScreen](#helixscreen),
  flashforge-x2600-recovery).

Outside the layer, in the same repository:
- `kas/<machine>.yml`: includes `kas/x2600.yml` of `kiln-x2600` (the SoC
  and family layers and meta-swupdate, itself on core's `kas/common.yml`)
  or, without a family, core's `kas/common.yml`; adds its own layers; names
  the machine and targets; and sets `BBMULTICONFIG = "<machine>-recovery"`
  and `KILN_RECOVERY_TMPDIR` in its `20-<machine>` section. It holds no
  `url:` or `commit:` of core or `kiln-x2600`: those are in
- `kas/pins.yml`, for the repository's own work and checks
  (`kas build kas/pins.yml:kas/<machine>.yml`, see [Pins](#pins)). Not in
  the tree yet: it comes with the repository split. Until then core and the
  printer layers are one checkout, with nothing to pin between them;
- a release script that writes the printer's release files into a folder
  (today `scripts/ad5x-release-files.sh`, `scripts/n4m-release-files.sh`),
  file names with maker and model (`flashforge-ad5x`, `elegoo-neptune4max`);
- `docs/`, and its tests.

## What core provides

Classes a printer layer may inherit: `kiln-image`, `kiln-skel`, `kiln-src`,
`kiln-patches`, `kiln-legal`, `kiln-rootfs-smoke`, `kiln_cargo`.

Variables a printer layer may read or set: the machine values above,
`KILN_SRC` (the kiln-os checkout; read only), `KILN_VARIANT`,
`KILN_PATCH_PKG` and `KILN_PATCH_DIRS` ([Patch folders](#patch-folders)),
and `kiln-image`'s `KILN_OVERLAYS`, `KILN_POST_BUILD`,
`KILN_POST_BUILD_ENV`, `KILN_BR2_CONFIG`, `KILN_PYC_ONLY`,
`KILN_PYTHON3_DROP`, `KILN_VERSION`.

The family layer gives its printers `KILN_FFX2600_DIR` (its folder:
`files/inittab`, the recovery's skeleton users).

**Paths and signatures.** Where a checkout is must not change a task
signature. `kiln.conf` keeps `KILN_SRC`, `KILN_RECOVERY_TMPDIR` and
`TOPDIR` out of them, so a task that reads a file by path must name it in
its `file-checksums` (or fetch it by `SRC_URI`): nothing else makes BitBake
notice that the file changed. A variable that holds a layer's own path
(`X := "${THISDIR}/..."`, `"${LAYERDIR}"`) gets a fixed `X[vardepvalue]`.

## LAYERVERSION

- Every layer sets `LAYERVERSION_<collection>`; all are `1` today.
- A layer that depends on another states the version it was written for,
  as an exact match:
  `LAYERDEPENDS_creator5 = "core kiln (=1) kilnx2600 (=1) flashforge-x2600 (=1)"`.
  BitBake stops at parse time when the version differs ("Layer 'creator5'
  depends on version = 1 of layer 'kiln', but version 2 is currently
  enabled"), so an old printer layer refuses a core it doesn't fit instead
  of building something odd.
- Because the match is exact, `LAYERVERSION` goes up **only for a breaking
  change** to this interface: a variable, class, include, hook, override or
  multiconfig name removed or renamed, or its meaning changed. Additions
  don't change it.
- A bump comes with an entry in [Changes](#changes) saying what a printer
  layer has to do. Each printer repository moves its `LAYERDEPENDS` when it
  moves its pin to that core.

## Patch folders

Kiln's patches to upstream packages are in kiln-os today, at the pinned
commit (`KILN_SRC`):
- `buildroot/patches/<folder>/<package>/*.patch` through
  `kiln-patches.bbclass`: `KILN_PATCH_PKG` names the package's folder,
  `KILN_PATCH_DIRS` the folders in apply order (files sorted inside each).
  The default is `"shared"`; a recipe that applies a printer's folder too
  (after the shared one, Buildroot's order) sets it itself: the Creator 5's
  klipper bbappend (`"shared creator5"`), display-connector and
  neptune4max-mcu-firmware (`"shared ${KILN_PRINTER}"`, only built for the
  Neptune). HelixScreen has its own `KILN_HELIX_PATCH_DIRS`
  ([HelixScreen](#helixscreen)).
- A recipe whose patch list has `${KILN_PRINTER}` in it must be
  `MACHINE_ARCH` (see "Same tune").
- Kernels: `kernel-ingenic66/patches/{shared,<board>}`,
  `kernel-mainline/patches/{shared,ad5x}`. U-Boot: one series,
  `u-boot/patches`. MCU firmware: `klipper/mcu-patches/{shared,<printer>}`,
  applied merged in number order, because the firmware's version is
  `git describe` of that chain.

Moving patches out of kiln-os: a printer's patches move to its repository
after its Yocto image has passed on the printer and its Buildroot build
retires. Each patch has one home at a time, moves with its history, and the
patched source tree must stay identical. Generic U-Boot and MCU patches stay
where they're used until a second user appears. Patch files in a layer
carry an `Upstream-Status` line and a public (noreply) author address;
patches under another licence (SimpleFOC's MIT patches) go in their own
folder with that licence.

## HelixScreen

The recipe and Kiln's shared patches are core's; it is skipped for a machine
until its SoC layer and its printer layer have a `helixscreen_git.bbappend`.

The SoC layer, under its override:
- `HELIX_PLATFORM`: upstream's `PLATFORM_TARGET` (X2600: `mips`);
- `HELIX_CPU_CFLAGS`, optional: the tune's CPU flags are always passed.

The printer layer, under `:<machine>`:
- `HELIX_PRINTER_IMAGES`, `HELIX_UNIT_IMAGES`: the pictures the image keeps
  (`none`: no filament unit);
- its patches, applied after the shared ones: `KILN_HELIX_PATCH_DIRS =
  "shared <printer>"` for a folder in kiln-os, and `SRC_URI` for files in the
  layer, in the order listed (`-p1`, no fuzz, with an `Upstream-Status` line):

```
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
HELIX_PRINTER_IMAGES:<machine> = "..."
HELIX_UNIT_IMAGES:<machine> = "none"
SRC_URI:append:<machine> = " file://0001-....patch"
```

`HELIX_KILN_<PRINTER>` (from `KILN_PRINTER`, upper case, `-` as `_`) is
defined for code only one printer has.

## Multiconfig names

- A printer's recovery OS is the multiconfig `<machine>-recovery`, in
  `conf/multiconfig/<machine>-recovery.conf`, with its own TMPDIR
  (`KILN_RECOVERY_TMPDIR`, on the build machine
  `/scratch/tmp/kiln-<machine>-recovery`).
- Names come from `MACHINE` because BitBake finds a multiconfig file through
  `BBPATH`, first match wins, and a printer repository can't see which names
  the others took. No printer takes a generic name.
- Neither the multiconfig's name nor its TMPDIR is part of a task signature.

## Pins

- Every kas repository entry has a `commit:` (with its `branch:`), and the
  kas container is pinned by digest.
- A printer repository pins the core and `kiln-x2600` commits it was tested
  with, and kiln-os, for its own work and checks. It moves them itself after
  testing a newer one; core doesn't move a printer's pins.
- A release pins each printer repository's commit (and `kiln-x2600`'s and
  kiln-os's) in one release kas file in core, and builds them together with
  the core it is in. That file
  - names `kiln-yocto:` too, with nothing under it (kas looks for every
    repository an include names, and that is this checkout);
  - gives each pinned repository `layers: {.: disabled}` (one without layers
    counts as a layer itself, and a printer's build has the other printers'
    repositories without layers);
  - includes each printer's `kas/<machine>.yml`, never its `kas/pins.yml`:
    in kas an included file's `url:` and `commit:` win over "this checkout",
    so with a core pin in the machine file the release would build that
    older core, without an error.

  A printer whose `LAYERDEPENDS` doesn't match the release's core doesn't
  parse, and is fixed or left out.

## Releases

- One release is one kiln-os commit for all its printers: every shipped
  printer's files are in the one kiln-os release, under one `SHA256SUMS`.
  Installed printers look for their update only in kiln-os's latest release.
- A printer that isn't ready can be left out of a release on purpose. Its
  printers then see no update in that release.
- Builds and releases run only on the maintainer's build machine. Pull
  requests on GitHub get parse-only checks: no builds, no secrets, no
  self-hosted runners.

## Checks

`layer-scope.py --strict` fails a pull request that puts an override at the
wrong level. `sametune.sh` is report-only: it prints what it finds and exits
0.

### check/layer-scope.py

Reads the layer files (no BitBake, no network) and lists overrides at the
wrong level, as in [Override names by level](#override-names-by-level):
machine confs outside their printer layer, machine names in core, SoC or
family layers (overrides, `COMPATIBLE_MACHINE`, comparisons), another
printer's name in a printer layer, SoC overrides in core or in a printer
layer, and a printer layer's bbappend of a recipe that isn't `MACHINE_ARCH`
([Same tune](#override-names-by-level)).

```sh
check/layer-scope.py                       # every meta-* layer here
check/layer-scope.py meta-kiln ../meta-creator5/meta-creator5
check/layer-scope.py meta-kiln --machine creator5=meta-creator5
check/layer-scope.py --strict              # exit 1 on findings
```

It finds machines from `conf/machine/*.conf`, SoC and family overrides from
`MACHINEOVERRIDES =.` in the layers' conf files, and a printer layer by its
collection being named after a machine. Give it the whole layer set, or
name the machines that aren't in it with `--machine`.

### check/sametune.sh

Compares `bitbake -S none` task signatures across machines, for the tasks
they share: the tune's package arch, `allarch` and native. A difference
there means a printer value reached a recipe every machine of the tune
shares (oe-selftest's `test_sstate_sametune_samesigs` idea).

```sh
# in a kas shell, one machine per TMPDIR; no task runs, nothing is fetched
check/sametune.sh dump /out/ad5x.sigs kiln-image-ad5x
check/sametune.sh dump /out/creator5.sigs kiln-image-creator5 creator5-mcu-firmware
# or from sigdata an earlier build or dump left (newest per task)
check/sametune.sh list /out/ad5x.sigs /path/to/TMPDIR recovery=/path/to/recovery-TMPDIR
# the report; a file's name is its machine
check/sametune.sh compare /out/ad5x.sigs /out/creator5.sigs /out/neptune4max.sigs
```

`dump` also keeps BitBake's `locked-sigs.inc` next to the list. Use
`BB_SIGNATURE_HANDLER = "OEBasicHash"` and no `BB_HASHSERVE` for these
runs: the sigdata file names then carry the task hash, which doesn't depend
on a hash server's state. For each recipe with differences the report gives
the first differing task and a `bitbake-diffsigs` command for it.

### GitHub

`.github/workflows/parse.yml` runs on pull requests: `kas dump` of each
printer's kas file in the kas container the build machine uses, and the
`layer-scope.py --strict` result, also in the job summary. No BitBake
build, no secrets, GitHub's own runners.

## Changes

- Interface 1: this file's first version wrote down the layers as they were.
  Before the repositories split, and so still interface 1:
  `meta-flashforge-x2600` exists (a Flashforge X2600 printer depends on it
  instead of `meta-ad5x`), the machine confs are in the printer layers,
  `KILN_KERNEL_TAG`, `KILN_KERNEL_FRAGMENTS`, `KILN_KERNEL_DTS` and
  `KILN_MAINLINE_BOARD` replace `KILN_KERNEL_MCU` and the kernel recipes' own
  board lists, `KILN_PATCH_DIRS` defaults to `"shared"`,
  the HelixScreen recipe is in core, `KILN_RM_WORK_EXCLUDE` is new, `kas/common.yml` has `meta-kiln` only, and
  the Neptune's multiconfig is `neptune4max-recovery`.
