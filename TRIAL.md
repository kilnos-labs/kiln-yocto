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
| 2026-12-14 19:42 | goal 3 Neptune: first run (stopped by patch-status QA) | 192 s | failed |
| 2026-12-14 19:46 | goal 3 Neptune, `-k` (5687 tasks, 3165 reused from goals 1-2): kernel 7.3.4, Python, Klipper, Moonraker... | 1677 s | 3 QA failures (GitHub archives, kernel buildpaths) |
| 2026-12-14 20:14 to 2026-12-15 01:17 | goal 3 fix rounds (each 88-188 s build + QEMU run) | see Problems | |
| 2026-12-15 01:17 | goal 3 image, final (5778 tasks) | 100 s | **ok**, QEMU 21/21 |
| 2026-12-15 01:18 | no-change rebuild | **20 s** (4 tasks run) | ok |
| 2026-12-15 01:20 | one changed Kiln script (kiln-system S61klipper, one line) | **99 s** (35 tasks run) | ok |
| 2026-12-14 18:41 | goal 1 rerun after the fix (4015 of 4355 tasks reused) | 1854 s | **ok**: Image + rootfs.ext4.zst |
| 2026-12-15 | Neptune complete image (U-Boot, eMMC, recovery, 8122 tasks), no-change rebuild | **55 s** (0 tasks rerun) | ok |
| 2026-12-15 | one changed Kiln script (kas/trial-onechange.yml: one comment line of S99neptune-boot-ok), first try | 258 s (67 tasks: kernel recompiled, 32) | ok; cause below |
| 2026-12-15 | same, after scoping REPRODUCIBLE_TIMESTAMP_ROOTFS to the image recipes | **247 s** (25 tasks: neptune4max-system 5, image 13, recovery 10, eMMC 1) | ok |

Why 247 s for one comment line: a new Kiln commit changes KILN_SRC's checkout, so bitbake
reparses all 5956 recipes (55 s; the no-change run reuses the parse cache), then rebuilds both
root filesystems because KILN_COMMIT/KILN_DATE_EPOCH are in their signatures (system do_rootfs
61 s, recovery do_rootfs 32 s, eMMC assemble 18 s, image SBOM 15 s, squashfs/cpio 6 s each).
The first try also recompiled the kernel: kernel.bbclass falls back to
REPRODUCIBLE_TIMESTAMP_ROOTFS for KBUILD_BUILD_TIMESTAMP, and it was set distro-wide from the
Kiln commit date. Now it is set only in the image recipes (same image output).

One changed Python package (kas/trial-pychange.yml, python3-pyserial PR bumped): **251 s**,
ok, 65 tasks (pyserial 19, image 13, recovery 10, pyserial-asyncio-fast 5, neptune4max-system
5, moonraker/klipper/display-connector 4 each, eMMC 1). It also reparsed everything (55 s: local.conf changed). The packages that
depend on pyserial only redo their package/QA tasks (hash equivalence keeps their outputs).

## Disk use (scratch folders)

On disk (zfs, compressed) / apparent, after each run (runs.log):

| After | tmp | sstate | downloads | hashserv | work (layers) |
|---|---|---|---|---|---|
| goal 1 failed run | 14G / 23G | 1.3G / 1.2G | 5.8G / 5.9G | 2.3M | 428M |
| goal 2 done | 9.1G / 15G | 6.1G / 5.9G | 5.8G / 5.9G | 2.9M | 428M |
| goal 3 done (2026-12-15 01:20) | 14G / 22G | 12G / 11G | 7.6G / 7.6G | 4.0M / 9.0M | 486M (2.9G apparent with QEMU disk) |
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
6. Kiln patches have no Upstream-Status: patch-status QA demoted to a warning (kiln-patches).
7. GitHub archive tarballs are rejected (src-uri-bad): klipper/moonraker fetched by git at the
   same commits (Kiln's archive sha256 sums were checked by hand: all match).
8. Kernel `/boot/config` held TMPDIR via CONFIG_EXTRA_FIRMWARE_DIR: firmware copied into the
   source tree, relative path; linux-firmware bbappend stages only the AP6212 files.
9. /boot empty: kernel-image/kernel-devicetree come via packagegroup-core-boot, which a Kiln
   image doesn't use: added to IMAGE_INSTALL, KERNEL_IMAGETYPE_SYMLINK=1 (/boot/Image link).
10. Read-only rootfs removes `shadow` after the postprocess; its prerm resets /usr/bin/passwd:
    the passwd wrapper moved to IMAGE_PREPROCESS_COMMAND.
11. BusyBox fragments ignored: BusyBox's kconfig keeps the first line of a symbol; the
    fragment's symbols now replace the base config's lines (TIMEOUT, STAT, TASKSET, IONICE).
12. SSH refused the key: OE's ROOT_HOME is /home/root; Kiln uses /root (distro ROOT_HOME).
13. dropbear host keys: /etc/dropbear -> /var/run/dropbear as Buildroot's dropbear package.
14. klippy died at import (`pty`): OE splits the stdlib; image takes python3-modules (all of it,
    as Buildroot's python3).
15. Moonraker died at import (`aiofiles`, imported by streaming-form-data): RDEPENDS added.
16. Moonraker never answered on 127.0.0.1: lo was down. Buildroot's packages install
    S-numbered scripts Kiln relies on (S40network `ifup -a`, S01syslogd, S02klogd, S02sysctl,
    S01seedrng, S11modules, S49chronyd); OE's are named differently. Recipe
    buildroot-initscripts installs Buildroot 2026.02.3's own copies. Also /etc/resolv.conf ->
    ../run/resolv.conf and /etc/mtab links as Buildroot's skeleton.
17. Kiln's two Buildroot post-build scripts (board/common, board/neptune4max) run unchanged
    in ROOTFS_POSTPROCESS with a small shim (BR2_CONFIG with BR2_KILN_PRINTER, HOST_DIR/bin/python3,
    BUILD_DIR with LICENCE.cypress): no change to them was needed.
5. GLIBC_GENERATE_LOCALES = "en_US.UTF-8" broke gawk-ptest (needs en_US.ISO-8859-1):
   dropped; IMAGE_LINGUAS = "" keeps locales out of images anyway.

## Review cleanups (yocto-expert review, 2026-12-15)

Applied between builds, one commit per item:
1. Layer scoping: every meta-kiln bbappend (busybox, python3, pillow, pyserial, curl, iproute2,
   nginx, networkmanager, chrony, rt-tests, ca-certificates, pv) acts only under `:kiln`
   (`inherit_defer` for pyserial's kiln-patches; chrony's privdrop flag checks DISTRO);
   linux-firmware's sysroot append only under `:neptune4max`. meta-kiln-x2600 and
   meta-kiln-rk3328 LAYERDEPENDS = core only (they use nothing from meta-kiln).
2. kas: 12 threads / -j 12 kept, `BB_LOADFACTOR_MAX = "1.0"` (16 CPUs; no /proc/pressure).
3. `BUILDHISTORY_COMMIT = "1"`.
4. `do_kiln_check_slot` (kiln-image.bbclass): compressed squashfs-zst against
   KILN_SLOT_MAX_BYTES, after do_image_squashfs_zst: 536870912 (Neptune p3/p4, assemble.sh),
   104857600 for X2600 machines (x2600.inc).
5. KLIPPER_COMMIT/KLIPPER_DESCRIBE in meta-kiln conf/distro/include/kiln-pins.inc;
   PACKAGE_CLASSES in kiln.conf; RM_WORK_EXCLUDE for the Kiln recipes debugged most;
   klipper's `INSANE_SKIP ldflags` dropped (c_helper.so links with ${LDFLAGS}; the next
   build's QA decides); kiln-neptune4max-emmc do_deploy without nostamp (its inputs are
   task deps, mcdepends and file-checksums on image/ and boot.cmd); static IDs
   (useradd-staticids, USERADD_ERROR_DYNAMIC=error): klipper 1000:1000, chrony 100:101,
   messagebus 101:102 (Buildroot's dbus user), www 998:998 (no Buildroot counterpart);
   xburst2 tune features conflict with fpu-soft.
6. tower-build.sh: idle check counts non-zombie autobuild processes in kiln-builder and,
   when its container is up, kiln-testbuild; checked before the copy and again right
   before the container starts.

Image changes from these: messagebus uid/gid 999:999 -> 101:102 (and chrony fixed at
100:101). Nothing else should change the image; the next build's buildhistory shows it.
Not done (owner decisions pending): SOURCE_DATE_EPOCH build date, rkbin licence, shared
hashserv, git-fetched Kiln tree + mirror tarballs + BB_NO_NETWORK, post-build files as recipes.

## Owner decisions applied (2026-12-15)

1. **Reproducible date** (Kiln 0aa75ff0): KILN_COMMIT and KILN_DATE_EPOCH are read from the
   Kiln checkout when the configuration is parsed (meta-kiln lib/kiln `git()`, addpylib).
   KILN_DATE_EPOCH (the commit's date) goes to Kiln's post-build.sh (kiln-version DATE),
   REPRODUCIBLE_TIMESTAMP_ROOTFS (file times in the rootfs, before: OE's 2018-03-09) and
   assemble.sh (SOURCE_DATE_EPOCH). The recovery post-build gets it too; its git describe /
   commit date now work, since the Kiln tree is a real checkout. do_rootfs depends on
   KILN_COMMIT and KILN_DATE_EPOCH. The git shim is gone. SOURCE_DATE_EPOCH_FALLBACK stays
   fixed: as a global variable it would rebuild every recipe at each Kiln commit.
2. **rkbin licence**: u-boot-kiln-neptune4max LICENSE = "GPL-2.0-or-later & Proprietary",
   LICENSE_FLAGS = "rockchip-rkbin", accepted only in kas/neptune4max.yml. The pinned rkbin
   commits (533f07f3, 9ec911a3) have no licence file (README only describes naming); rkbin's
   LICENSE (added 2023, b4558da) is fetched at its latest revision cfa41e40, sha256
   1b3cfbd2..., md5 e1d83c54..., in LIC_FILES_CHKSUM (OE has a generic "Proprietary"; NO_GENERIC_LICENSE is refused for it).
   The image's do_image_complete depends on u-boot's and the MCU firmware's do_deploy, so
   image_license.manifest lists them.
3. **Shared hash server**: containers on the Tower, from the pinned kas image, bitbake
   6e260eb copied to <build root>/hashserv-bitbake, database
   <build root>/hashserv/hashserv.db (the earlier "auto" database, kept):
   - `kiln-yocto-hashserv`: read-write, `--bind :8686`, only on the docker networks
     `kiln-yocto` (builds, with internet) and `kiln-yocto-offline` (internal, no route out).
     Builds: `BB_HASHSERVE = "kiln-yocto-hashserv:8686"`.
   - `kiln-yocto-hashserv-ro`: `--read-only --anon-perms @read`, host port 8687 (LAN).
     Checked: stats answer on both; a write (gc-mark) on 8687 is refused (connection closed).
   Nothing is forwarded or published outside the LAN.

   Another machine on the LAN (read-only), in its local.conf:
   ```
   BB_SIGNATURE_HANDLER = "OEEquivHash"
   BB_HASHSERVE = "auto"                      # its own local server for its own hashes
   BB_HASHSERVE_UPSTREAM = "<tower>:8687"     # the Tower's read-only port
   SSTATE_MIRRORS = "file://.* http://<tower>:<port>/sstate/PATH;downloadfilename=PATH"
   ```
   The sstate needs an HTTP server on the Tower serving <build root>/sstate
   read-only (for example a small nginx container with that folder mounted :ro on a LAN
   port). Not running yet: no other machine uses it so far (criterion 4).
4. **Offline-capable builds**: the Kiln tree is kas repo `kiln-os`
   (file:///scratch/kiln-mirror/kiln-os.git, pinned commit, KILN_SRC=/scratch/work/kiln-os)
   instead of the /kiln mount. tower-build.sh brings a missing commit into the bare mirror
   as a git bundle (KILN_REF and the version tags it reaches), fetched on the Tower: no push,
   no Gitea, no credentials in builds. `BB_GENERATE_MIRROR_TARBALLS = "1"`, `INHERIT +=
   "own-mirrors"`, `SOURCE_MIRROR_URL = "file:///mirror/"` with
   <source mirror> mounted read-only at /mirror. Proof run: below.

## Success criteria (study section 7)

| # | Criterion | Status |
|---|---|---|
| 1 | Image passes the builder's QEMU check (boots, Klipper host up, Moonraker answers) | **pass for boot 1** (21/21 checks of scripts/qemu-n4m-test.sh, a subset of Kiln's qemu-image-test.sh: no U-Boot, A/B, recovery, Wi-Fi/NM, nginx, display checks) |
| 2 | System squashfs within 10% of Buildroot's 55.7 MB | **not comparable yet**: OE 50,286,592 B without NetworkManager, nginx, Fluidd, Mainsail, git, display_connector, ustreamer, MCU firmware, carried recovery; Buildroot measured 56,737,792 B (2026-12-13) and 66,809,856 B (2026-12-14 17:07) |
| 3 | Cold build; no-change rebuild < 5 min; one changed Kiln script < 5 min | no-change **20 s**, one script **99 s** (pass); no clean cold Neptune build measured (goal 1 cold: 3259 + 1854 s for qemuarm64) |
| 4 | Second machine with Tower sstate + hashserv: < 20 min, >= 90% setscene | not started |
| 5 | SPDX SBOM and license manifest | **pass**: image .spdx.json (deploy/spdx 245M) + license.manifest, package.manifest, image_license.manifest, by default |
| 6 | X2600 smoke test (pass / blockers) | **pass** (C/glibc/BusyBox; Rust not tried) |
| 7 | Hours logged | session 2026-12-14 17:40 to 2026-12-15 01:25 (about 7.75 h wall clock, builds included) |

## Not done / remaining

Goal 3 stopped at this milestone (image boots in QEMU, Klipper + Moonraker up). Left:
- Packages of neptune4max_defconfig not in the image yet: NetworkManager (+dbus, nmcli),
  nginx + Fluidd + Mainsail (Kiln packages), git/libcurl, display-connector (+python3-nextion,
  watchdog, aiohttp), ustreamer, neptune4max-mcu-firmware (klipper_mcu: S55klipper-mcu loops
  on "/usr/bin/klipper_mcu: not found"), iw/wpa config checks, numpy is in (via klipper).
- Rootfs trims Buildroot gets from PYTHON3_PYC_ONLY (OE keeps .py + __pycache__).
- U-Boot (wrapping board/neptune4max/uboot/build.sh with the rkbin PINS), eMMC image
  (image/assemble.sh), recovery image, boot.scr, then the full qemu-image-test.sh (A/B switch,
  fallback, recovery). meta-rockchip not used (nothing needed it so far).
- .swu with meta-swupdate; criterion 4 (second machine with sstate mirror + hashserv).
- Clean cold-build time for the Neptune image (this run reused goal 1-2 sstate).
- X2600: Rust with OE's rustc, kernel 6.6, U-Boot/SPL; AD5X image.
- device.toml -> MACHINE generator (machine conf written by hand).
