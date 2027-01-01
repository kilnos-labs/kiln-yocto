# Printer interface

The contract between Kiln's core layer, the SoC and family layers, and the
printer layers. It is what a printer layer may rely on, and what it has to
provide. Each printer has a repository of its own (issue #1).
Anything in core that this file doesn't name is internal: a printer that
needs more asks for it in core instead of bbappending core's recipes.

Interface version: **1** (`LAYERVERSION_kiln = "1"`, `LAYERVERSION_kilnx2600 = "1"`).

Status: the printers' layers are in their own repositories, and builds take
them from there at the commits `kas/printers.yml` pins. Only the FLSUN layers
are still in this repository.

## Repositories and maintainers

| Repository | Holds | Maintainers |
|---|---|---|
| `kiln-yocto` (core) | `meta-kiln` (distro `kiln`, Kiln's apps, classes), the shared kas files, the checks, the release tooling | djvalic |
| `kiln-x2600` | `meta-kiln-x2600` (SoC: tune, kernels, SPL and U-Boot, chainload) and `meta-flashforge-x2600` (family: what the Flashforge X2600 printers share) | djvalic, jolting |
| `meta-ad5x` | the Flashforge AD5X: the reference printer that core changes are checked against | djvalic |
| `meta-neptune4max` | the Elegoo Neptune 4 Max, with `meta-kiln-rk3328` (SoC) (and with display-connector and the ZNP-K1 board files until a second Neptune model) | djvalic |
| `meta-creator5` | the Flashforge Creator 5 / 5 Pro | jolting |
| `meta-ad5m` | the Flashforge Adventurer 5M, with `meta-kiln-r528` (SoC) | DIEHARDave |
| `meta-snapmakeru1` | the Snapmaker U1, with `meta-kiln-rk3562` (SoC) | DIEHARDave |
| FLSUN | in `kiln-yocto` for now: `meta-kiln-rv1126`, `meta-kiln-a133` (SoCs), `meta-flsun` (what the FLSUN printers share), `meta-flsunt1` (T1 Pro), `meta-flsunv400`; a repository of their own is the FLSUN maintainers' call | DIEHARDave, djvalic |

Every printer repository is GPL like kiln-os, carries no vendor files, and
builds its firmware from source. The Neptune's boot loader still packs
Rockchip's rkbin binaries (accepted for the Neptune and the FLSUN T1 only,
each in its own kas file, fetched at a pinned commit and never stored in a
repository, until a source-built replacement works on that SoC);
a source-built TPL and TF-A replaces them once tested on a printer.
`meta-kiln-rk3328` is in `meta-neptune4max`, and `meta-kiln-rk3562` in
`meta-snapmakeru1`, each with the only printer that uses it. A second printer
of that SoC needs the layer in a repository of its own, as `kiln-x2600`.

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

### Order

All of Kiln's layers have `BBFILE_PRIORITY` 10, so BitBake applies their
bbappends, and looks for conf files and classes, in the order of `BBLAYERS`.
kas sorts that list by `prio` (higher first), then by the repository's name,
then the layer's. Every Kiln layer in a kas file therefore has a `prio`, so
its place doesn't depend on which repository it is in: 30 `meta-ad5x`,
`meta-creator5`, `meta-ad5m` and the FLSUN family and printers; 25
`meta-flashforge-x2600`; 20 `meta-kiln`; 15 the SoC layers; 10
`meta-neptune4max` and `meta-snapmakeru1`. This is v1.3.1's order.
Changing a value can change images.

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

In the printer's repository, beside the layer:
- its tests (`meta-neptune4max`: `scripts/qemu-image-test.sh`, which a release
  runs from the pinned checkout) and `docs/`.

In core:
- `kas/<machine>.yml`: includes `kas/x2600.yml` (the SoC and family layers
  and meta-swupdate, itself on `kas/common.yml`) or, without a family,
  `kas/common.yml`; names the printer's layers, each with its `prio`
  ([Order](#order)); names the machine and targets; and sets
  `BBMULTICONFIG = "<machine>-recovery"` and `KILN_RECOVERY_TMPDIR` in its
  `20-<machine>` section. It has no `url:` or `commit:`: those are in
- `kas/printers.yml`, the one list of the printers' repositories and their
  commits ([Pins](#pins));
- its line in `scripts/printers.sh`, for a release;
- the release files: Kiln's `tools/release.sh` makes them, with maker and
  model in the names (`flashforge-ad5x`, `elegoo-neptune4max`).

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
- Every layer names the version of `kiln` it needs, the SoC layers too
  (`meta-kiln-rk3328` and `meta-kiln-rk3562`: from their next pin).
- A bump comes with an entry in [Changes](#changes) saying what a printer
  layer has to do. The pull request that bumps it moves the pins too, to
  commits of the printers' repositories with the new `LAYERDEPENDS`: with the
  old ones the build doesn't parse.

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
- `kas/printers.yml` has the printers' repositories, each at a commit of its
  `main`. The commits are decided in kiln-os (`tools/printer-repos.toml`) and
  copied here by `scripts/pins.py --write`; builds, releases and the pull
  request check stop when they differ. `kas/common.yml` includes it, so every build checks out all of
  them; `layers: {.: disabled}` keeps one from being a layer until a machine's
  kas file names its layers.
- A merge in a printer's repository changes no build. Its new commit gets in
  by a pull request on kiln-os that moves the pin ([releases.md](releases.md), "A
  maintainer's change"). The maintainer opens it; core doesn't move a
  printer's pin without them.
- A release's kas file (`kas/release-*.yml`) records the commit of every
  repository, as kas `overrides:` (they change only a repository the build
  names). `scripts/release.sh` writes them and stops when one is missing.
- To build with changes of your own, a kas file after the machine's with your
  clone's `url`, `branch` and `commit`, under `overrides:` `repos:`.
- On the build machine the repositories come from bare mirrors
  (`scripts/tower-build.sh`): the pinned commits are brought there before
  the container starts, and the container has no login to anything.

  A printer whose `LAYERDEPENDS` doesn't match core's version doesn't parse,
  and is fixed or left out.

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
wrong level, or that pins a layer written for another interface version. `sametune.sh` is report-only: it prints what it finds and exits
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
# and the printers', at their pinned commits
KAS_WORK_DIR=/tmp/repos kas checkout --skip setup_environ --skip write_bbconfig kas/printers.yml
check/layer-scope.py --strict --repos /tmp/repos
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
printer's kas file in the kas container the build machine uses, and
`layer-scope.py --strict` on the layers here and in the pinned repositories,
which kas takes from GitHub; the result is in the job summary too.
`check/pins.sh` compares `kas/printers.yml` with the pinned kiln-os. No BitBake
build, no secrets, GitHub's own runners.

`.github/workflows/printer-repo.yml` is the same for a pull request in a
printer's repository, which calls it at a kiln-yocto commit: kas resolves the
printer's kas files with the pull request's files in place of the pin, and
`check/printer-repo.py` reads the files (its header lists what it checks). On
your own machine, from a clone of this repository:

```sh
check/printer-repo.sh meta-creator5 ../meta-creator5 creator5
```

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
- After v1.3.1, still interface 1: the printers' layers are in their own
  repositories (`kas/printers.yml`), each kas layer entry has a `prio`, and
  a SoC layer's `LAYERDEPENDS` names the version of `kiln` too. kiln-os
  decides their commits, and their folder `kiln-os/` is laid over the kiln-os
  checkout (`KILN_SRC`) before a build: a recipe finds the files where they
  always were, and `KILN_COMMIT` is still the kiln-os commit.
