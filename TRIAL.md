# Kiln OS Yocto trial: log

Owner's go: "let's get yocto up and running" (2026-12-14). Plan and success
criteria: the build-system notes (section 7, not published). Build data on
the build machine (the Tower): <build root>.

## Setup (facts)

- Yocto 6.0 **Wrynose**, checked 2026-12-14 on wiki.yoctoproject.org/wiki/Releases:
  LTS until April 2030, bitbake 2.18 (Blacksail 6.1 is newer but 6 months only).
- Pins (kas/common.yml): bitbake 2.18 `6e260eb6`, openembedded-core wrynose `1dc4b909`
  (2026-11-24), meta-openembedded wrynose `e720cf76` (meta-oe, meta-python,
  meta-networking, meta-webserver). meta-rockchip wrynose `9d02575b` and meta-swupdate
  wrynose `ec31ac37` exist but are not used yet (see "Not done").
- kas 5.5 container `ghcr.io/siemens/kas/kas@sha256:4b210b0b…5e94`, run by
  scripts/tower-build.sh: waits while kiln-builder runs autobuild, rsyncs this repo,
  `nice -n 19 ionice -c3`, BB_NUMBER_THREADS=12, PARALLEL_MAKE=-j12, rm_work,
  buildstats, buildhistory, OEEquivHash with a local hashserv (BB_HASHSERVE=auto,
  db in /scratch/hashserv). Every run is logged with wall time and disk use in
  <build root>/runs.log.
- Kiln sources: `git archive` of the Kiln tree at **41dcfdac** (wt-n4m-merged), mounted
  read-only at /kiln (KILN_SRC). Recipes read Kiln's files through `file://` (checksummed
  file by file).

## Layers in this repo

- meta-kiln: distro `kiln` (BusyBox init + eudev, glibc, IPK), kiln-src/kiln-patches/
  kiln-image classes, BusyBox with Buildroot's base config + Kiln fragments, kiln-system,
  kiln-users, klipper, moonraker, python3-inotify-simple/libnacl/streaming-form-data.
- meta-kiln-rk3328: platform include (cortexa53-crypto, /lib not /lib64).
- meta-neptune4max: machine, mainline 7.3.4 kernel with Kiln's config + DTS,
  neptune4max-system, image `kiln-image-neptune4max`.
- meta-kiln-x2600: `tune-xburst2.inc`, `x2600.inc`, machine `x2600-smoke`, gcc-cross
  defaults, kiln-hello.

## Runs (measured)

| Run | What | Wall time | Result |
|---|---|---|---|
| 2026-12-14 17:45 | parse only (2954 recipes, cold) | 45 s | ok |
| 2026-12-14 17:46 | goal 1 qemuarm64 core-image-minimal, cold (empty sstate/downloads) | 3259 s | failed at task ~4000/4355: gawk-ptest QA (locales) |
| 2026-12-14 19:12 | goal 2 x2600-smoke: kiln-hello, busybox, core-image-minimal (1650 of 3385 tasks reused, mostly -native) | 1646 s | **ok** first try |
| 2026-12-14 18:41 | goal 1 rerun after the fix (4015 of 4355 tasks reused) | 1854 s | **ok**: Image + rootfs.ext4.zst |

## Disk use (scratch folders)

On disk (zfs, compressed) / apparent, after each run (runs.log):

| After | tmp | sstate | downloads | hashserv | work (layers) |
|---|---|---|---|---|---|
| goal 1 failed run | 14G / 23G | 1.3G / 1.2G | 5.8G / 5.9G | 2.3M | 428M |
| goal 2 done | 9.1G / 15G | 6.1G / 5.9G | 5.8G / 5.9G | 2.9M | 428M |
| goal 1 done (rm_work) | 7.0G / 12G | 3.5G / 3.4G | 5.8G / 5.9G | 2.5M | 428M |

## Goal 2: X2600 compiler smoke test (2026-12-14)

Tune `tune-xburst2.inc` = oe-core mipsel o32 hard-float + `-march=mips32r5 -mfp64
-mnan=2008` (Buildroot's own wrapper flags, read from its gcc on the release builder),
gcc-cross configured `--with-arch=mips32r5 --with-nan=2008 --with-fp-32=64` (as
Buildroot), QEMU_EXTRAOPTIONS `-cpu P5600` (as tools/test_kiln_agent.sh). No other change
was needed: OE gcc 15.3.0 + glibc 2.43 built, BusyBox built, the image's postinsts ran in
qemu-user. scripts/x2600-check.sh output:

| File | e_flags | ISA | CPR1 | FP ABI | interpreter |
|---|---|---|---|---|---|
| Buildroot busybox, libc.so.6, ld (release builder output) | 0x70001407 nan2008 o32 | MIPS32r5 | 64 | Hard float (32-bit CPU, 64-bit FPU) | /lib/ld-linux-mipsn8.so.1 |
| OE busybox, busybox.nosuid, libc.so.6, ld-linux-mipsn8.so.1, kiln-hello | 0x70001407 nan2008 o32 | MIPS32r5 | 64 | Hard float (32-bit CPU, 64-bit FPU) | /lib/ld-linux-mipsn8.so.1 |

- `qemu-mipsel -cpu P5600`: `kiln-hello: glibc 2.43, sqrt(2)=1.4142135623730951, 0/0
  bits=7ff8000000000000 (quiet bit set: nan2008)`, exit 0; `busybox echo` exit 0.
- Negative control `-cpu 24Kf`: "ELF binary's NaN mode not supported by CPU", exit 1.
- Not done: Rust (OE rustc with `+mips32r5,+fp64,+nan2008` LLVM features), the 6.6 kernel,
  U-Boot/SPL, ldconfig-native's nan2008 handling beyond "the image built".

## Problems and fixes

1. kas container: needs `--user root` with USER_ID/GROUP_ID (entrypoint remaps `builder`);
   `nice`/`ionice` as the docker entrypoint wrapped around /container-entrypoint.
2. Arguments through ssh: quoted with `printf %q` around the whole remote command.
3. kas without `.git` resolves paths from the kas file's folder: the rsync keeps `.git`.
4. Wrynose renames: DISTRO_FEATURES_BACKFILL_CONSIDERED -> DISTRO_FEATURES_OPTED_OUT;
   defaultsetup.conf already includes no-static-libs/security_flags/uninative.
5. GLIBC_GENERATE_LOCALES = "en_US.UTF-8" broke gawk-ptest (needs en_US.ISO-8859-1):
   dropped; IMAGE_LINGUAS = "" keeps locales out of images anyway.

## Success criteria (study section 7)

| # | Criterion | Status |
|---|---|---|
| 1 | Image passes the builder's QEMU check (boots, Klipper host up, Moonraker answers) | open |
| 2 | System squashfs within 10% of Buildroot's 55.7 MB | open |
| 3 | Cold build; no-change rebuild < 5 min; one changed Kiln script < 5 min | open |
| 4 | Second machine with Tower sstate + hashserv: < 20 min, >= 90% setscene | not started |
| 5 | SPDX SBOM and license manifest | open |
| 6 | X2600 smoke test (pass / blockers) | **pass** (C/glibc/BusyBox; Rust not tried) |
| 7 | Hours logged | open |

## Not done / remaining
