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

## Disk use (scratch folders)

## Problems and fixes

## Success criteria (study section 7)

| # | Criterion | Status |
|---|---|---|
| 1 | Image passes the builder's QEMU check (boots, Klipper host up, Moonraker answers) | open |
| 2 | System squashfs within 10% of Buildroot's 55.7 MB | open |
| 3 | Cold build; no-change rebuild < 5 min; one changed Kiln script < 5 min | open |
| 4 | Second machine with Tower sstate + hashserv: < 20 min, >= 90% setscene | not started |
| 5 | SPDX SBOM and license manifest | open |
| 6 | X2600 smoke test (pass / blockers) | open |
| 7 | Hours logged | open |

## Not done / remaining
