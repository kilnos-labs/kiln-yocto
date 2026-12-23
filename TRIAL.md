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

## Neptune 4 Max: complete image (milestone A, 2026-12-15)

What the build makes (target `kiln-neptune4max-emmc`, 8122 tasks, recovery in multiconfig
`recovery`): Kiln's U-Boot with the pinned rkbin blobs (idbloader, u-boot.itb), the system
squashfs (zstd, /boot/Image + dtb inside, 512 MiB slot checked by do_kiln_check_slot), the
recovery initramfs (uInitrd, carried in the system image and in the recovery partition),
boot.vfat / recovery.vfat and the full eMMC image from Kiln's image/assemble.sh (A/B system
slots, recovery, data), plus SHA256SUMS and kiln-version: the same `neptune4max-out/` files as
Buildroot's board/neptune4max/build.sh.

### Tests (the same unchanged Kiln tests on both)

| Test | Yocto (2026-12-15: t5, t6, t7, t8 on the final image) | Buildroot reference (cd1fcffe) |
|---|---|---|
| tools/check_vendor_free.sh --no-stock | CLEAN (6068 files) | CLEAN |
| board/neptune4max/test/test_neptune_bootscript.sh | 19/19 | 19/19 |
| Kiln's qemu-image-test.sh (boot, A/B switch and fallback, recovery, NM/Wi-Fi, nginx, Moonraker, Klipper, display...) | **117 passed, 1 failed** | **117 passed, 1 failed** |

The one failure is the same on both: "display_connector started again by its supervisor
after it exits (no screen)". In QEMU there is no screen; display.py logs "No baud rate
suited" and keeps retrying inside the process instead of exiting, so the supervisor never
restarts it. A Kiln-side issue (test or display_connector), not a build-system one.
Earlier failures and their causes (fixed): Moonraker crash without ldconfig (libnacl finds
libsodium through the libsodium.so link: now shipped, as Buildroot does); "boot confirmed"
once in t3, a race between the test's own read-only mount of p1 over SSH and S98's
read-write confirm (not seen in t5/t6).

### Sizes

| | Yocto | Buildroot | |
|---|---|---|---|
| system squashfs as built (zstd level 19 / Buildroot default) | 68,145,152 | 66,809,856 | Buildroot's includes 3,733,389 B of .stamp_*/.files-list* (Kiln bug, fixed in 32466854) |
| system squashfs, both repacked, zstd 19, Buildroot without the stamp files | **68,038,656** | **65,769,472** | **+3.4%** (+3.4% at level 15: 68,612,096 / 66,342,912) |
| system tree uncompressed | 177,125,757 B, 6696 entries | 160,568,425 B, 6183 entries | |
| recovery cpio.zst (uInitrd = this + 64 B header) | 4,945,548 | 4,513,859 | +9.6% (was +25% before the recovery fixes below) |
| neptune4max-emmc.img.zst | 146,829,577 | 143,705,780 | +2.2% |
| boot.vfat / recovery.vfat | 67,108,864 / 134,217,728 | same | fixed sizes |

Sizes are of the final image (the clean cold build below). Two builds of one commit (cold and
incremental) give the same squashfs size but not the same bytes (superblock root inode
reference differs): not bit-reproducible yet.

### File-by-file diff of the system squashfs (normalised: /bin,/sbin,/lib merged into /usr,
.so versions, dist-info versions, __pycache__ .pyc in place)

Final image: 5789 entries in both, 326 only in Buildroot (4.82 MB), 853 only in Yocto
(26.2 MB, of which 15.4 MB is the kernel under another name). Tool:
scripts/sqdiff.py on `unsquashfs -lls` listings. Explained or fixed, by cause:

- Kernel: /boot/Image (Buildroot) vs /boot/Image-7.3.4-neptune + link (OE's kernel naming);
  the same kernel config and dtb; boot.scr loads /boot/Image (the link).
- OE splits / alternatives names (same programs): busybox.nosuid + busybox.suid, ip.iproute2,
  tc.iproute2, *.util-linux, *.e2fsprogs, login.shadow, dropbearmulti, sudo in /usr/lib/sudo
  (Buildroot /usr/libexec/sudo), libtinfo + libncursesw (Buildroot one libncurses),
  libevent_core/extra naming.
- OE-only small extras: shadow (useradd for chrony, dbus, nginx, kiln-users), kmod tool
  (eudev), libnsl, zoneinfo (559 entries, tzdata package layout), debugfs/e2fsprogs tools,
  NetworkManager 1.56 plugin dir name, /etc/hosts with OE's IPv6 lines (same two Buildroot
  entries), wpa_supplicant +2.0 MB (OE's config: more features), uInitrd +1.1 MB (recovery
  below), pycares bundles c-ares (Buildroot: libcares.so).
- Buildroot-only, not needed: pyserial's Windows/OSX/Java/cli modules and miniterm, pycparser
  2.23's ply/tables (Yocto 3.0 has none), libturbojpeg (no user; Pillow uses libjpeg),
  OpenSSL's legacy provider, lastlog2, hwlatdetect (rt-tests' Python script), compile_et awk
  files, nginx *.default files, wpa_supplicant's ifupdown hooks (NetworkManager is used),
  older CA certificates removed from the 2026-08 bundle (289 -> 241 entries), stray
  cpython-313 caches of /usr/libexec/neptune/board-notes and the nozzle-guard plugin.
- Fixed (2026-12-15): **/usr/lib/os-release** had only the two lines Kiln's post-build
  appends and no /etc/os-release (Buildroot's base file was missing; read by Moonraker,
  ad5x-fbstream and recovery's neptune-flash): os-release bbappend with Buildroot's keys (ID
  stays "buildroot", as Kiln's post-build says), in both images. **netbase** for
  /etc/services and /etc/protocols (Buildroot's skeleton has them), both images. Python
  without _lzma/_zstd and kmod without xz, as Buildroot: liblzma and libzstd leave the image.
  **syslogd/klogd** (both images): Buildroot's S01syslogd/S02klogd were installed but the
  applet links are in OE's busybox-syslog, which no image had, so no log daemon ran (the
  QEMU test does not check it): busybox-syslog now carries only the links; checked in QEMU
  (both running, /var/log/messages written). **Recovery BusyBox** had the system's fragments
  (the machine conf, parsed after conf/multiconfig/recovery.conf, set them with "="): now ?=,
  the recovery gets nc and crond as Buildroot's. **Recovery util-linux**: the 59 programs of
  Buildroot's recovery instead of the whole package (-6.8 MB uncompressed), no pzstd, the
  /etc/cron/crontabs and udhcpc hook folders.
  Earlier: PYC_ONLY, stdlib and util-linux/iproute2 lists matched program by program,
  ldconfig/X11/etc. opted out, xtables/setuptools/aenum/yaml/msgpack/certifi/pycurl dropped.
- (Done 2026-12-15, see "Package upgrades" below: all now at Buildroot's versions.) Older in Yocto than in Kiln's Buildroot (owner to decide; Wrynose's versions): **dropbear
  2025.89 (Buildroot 2026.91), OpenSSL 3.5.9 LTS (3.6.2)**, nginx 1.28.3 (1.30.2), curl
  8.19.0 (8.20.0), libusb 1.0.29 (1.0.30), libcap 2.77 (2.78). Newer: most others (table).

### Parity table: neptune4max_defconfig packages and their Yocto counterparts

| Buildroot package | Buildroot version | OE recipe | OE version | Status |
|---|---|---|---|---|
| busybox | 1.37.0 | busybox | 1.37.0 | in image |
| c-ares | 1.34.6 | (in python3-pycares) | bundled | in image: pycares builds its own c-ares into _cares.abi3.so (no libcares.so) |
| ca-certificates | 20260223 | ca-certificates | 20260816 | in image |
| chrony | 4.8 | chrony | 4.8 | in image |
| dbus | 1.14.10 | dbus | 1.16.2 | in image |
| display-connector | a9c7a63fa | display-connector | 0+git | in image |
| dosfstools | 4.2 | dosfstools | 4.2 | in image |
| dropbear | 2026.91 | dropbear | 2026.91 (meta-kiln version recipe; Wrynose 2025.89) | in image |
| e2fsprogs | 1.47.3 | e2fsprogs | 1.47.4 | in image |
| eudev | 3.2.14 | eudev | 3.2.14 | in image |
| expat | 2.8.1 | expat | 2.8.3 | in image |
| fluidd | 1.38.1 | fluidd | 1.38.1 | in image |
| gcc-final | 14.3.0 | gcc-runtime | 15.3.0 | in image - runtime libs (libgcc, libstdc++) |
| git | 2.53.0 | git | 2.53.0 | in image |
| glibc | 2.42-67 | glibc | 2.43+git | in image |
| ifupdown-scripts | - | buildroot-initscripts | 1.0 | in image - buildroot-initscripts (S40network) |
| initscripts | - | buildroot-initscripts | 1.0 | in image - buildroot-initscripts (S11modules), -skel (rcS, rcK) |
| iproute2 | 6.17.0 | iproute2 | 6.19.0 | in image |
| iw | 6.17 | iw | 6.17 | in image |
| jpeg-turbo | 3.1.2 | libjpeg-turbo | 3.1.3 | in image |
| kiln-system | 1 | kiln-system | 1.0 | in image |
| klipper | 29d4ec2d6 | klipper | 0.13.0+git827 | in image |
| kmod | 33 | kmod | 34.2 | in image |
| libatomic_ops | 7.8.4 | libatomic-ops | - | not needed - not in the Yocto image: no OE package links it |
| libbsd | 0.12.2 | libbsd | 0.12.2 | in image |
| libcap | 2.78 | libcap | 2.78 (meta-kiln; Wrynose 2.77) | in image |
| libcurl | 8.20.0 | curl | 8.20.0 (meta-kiln; Wrynose 8.19.0) | in image |
| libevent | 2.1.12 | libevent | 2.1.13 | in image |
| libffi | 3.4.8 | libffi | 3.5.2 | in image |
| libglib2 | 2.86.5 | glib-2.0 | 2.88.4 | in image |
| libmd | 1.1.0 | libmd | 1.1.0 | in image |
| libndp | 1.9 | libndp | 1.9 | in image |
| libnl | 3.11.0 | libnl | 3.12.0 | in image |
| libopenssl | 3.6.2 | openssl | 3.6.2 (meta-kiln; Wrynose 3.5.9 LTS) | in image |
| libsodium | 1.0.22 | libsodium | 1.0.22 | in image |
| libusb | 1.0.30 | libusb1 | 1.0.30 (meta-kiln; Wrynose 1.0.29) | in image |
| libxcrypt | 4.5.2 | libxcrypt | 4.5.2 | in image |
| libzlib | 1.3.2 | zlib | 1.3.2 | in image |
| linux | 7.3.4 | linux-kiln-neptune4max | 7.3.4 | in image - Kiln config + fragments, own recipe |
| linux-firmware | 20251011 | linux-firmware | 20260410 | in image |
| mainsail | 2.19.0 | mainsail | 2.19.0 | in image |
| moonraker | 73e8d7976 | moonraker | 0.11.0+git11 | in image |
| ncurses | 6.6-20251231 | ncurses | 6.6.20251231 (meta-kiln; Wrynose 6.6) | in image |
| neptune4max-mcu-firmware | 29d4ec2d6 | neptune4max-mcu-firmware | 0.13.0+git827 | in image |
| neptune4max-system | 1 | neptune4max-system | 1.0 | in image |
| network-manager | 1.52.1 | networkmanager | 1.56.0 | in image |
| nginx | 1.30.2 | nginx | 1.30.2 (meta-kiln; Wrynose 1.28.3) | in image |
| numactl | 2.0.19 | numactl | 2.0.19 | in image |
| pcre2 | 10.47 | libpcre2 | 10.47+git | in image |
| python-aiodns | 4.0.0 | python3-aiodns | 4.0.0 | in image (added) |
| python-aiofiles | 25.1.0 | python3-aiofiles | 25.1.0 | in image |
| python-aiohappyeyeballs | 2.6.1 | python3-aiohappyeyeballs | 2.6.1 | in image |
| python-aiohttp | 3.13.3 | python3-aiohttp | 3.13.5 | in image |
| python-aiosignal | 1.4.0 | python3-aiosignal | 1.4.0 | in image |
| python-attrs | 25.4.0 | python3-attrs | 25.4.0 | in image |
| python-brotli | 1.2.0 | python3-brotli | 1.2.1 | in image (added) |
| python-can | 4.6.1 | python3-can | 4.6.1 | in image |
| python-cffi | 2.0.0 | python3-cffi | 2.0.0 | in image |
| python-dbus-fast | 3.1.2 | python3-dbus-fast | 4.0.0 | in image |
| python-distro | 1.9.0 | python3-distro | 1.9.0 | in image |
| python-frozenlist | 1.8.0 | python3-frozenlist | 1.8.0 | in image |
| python-greenlet | 3.3.0 | python3-greenlet | 3.4.0 | in image |
| python-idna | 3.11 | python3-idna | 3.11 | in image |
| python-inotify-simple | 2.0.1 | python3-inotify-simple | 2.0.1 | in image |
| python-jinja2 | 3.1.6 | python3-jinja2 | 3.1.6 | in image |
| python-libnacl | 2.1.0 | python3-libnacl | 2.1.0 | in image |
| python-markupsafe | 3.0.3 | python3-markupsafe | 3.0.3 | in image |
| python-multidict | 6.7.0 | python3-multidict | 6.7.1 | in image |
| python-nextion | 2.0.0 | python3-nextion | 2.0.0 | in image |
| python-numpy | 2.4.0 | python3-numpy | 2.4.3 | in image |
| python-packaging | 25.0 | python3-packaging | 26.0 | in image |
| python-pillow | 12.0.0 | python3-pillow | 12.2.0 | in image |
| python-propcache | 0.4.1 | python3-propcache | 0.4.1 | in image |
| python-pybind | 3.0.1 | python3-pybind11 | - | n/a - build-time only (no target files in Buildroot either) |
| python-pycares | 5.0.1 | python3-pycares | 5.0.1 | in image (added) |
| python-pycparser | 2.23 | python3-pycparser | 3.0 | in image |
| python-serial | 3.5 | python3-pyserial | 3.5 | in image |
| python-serial-asyncio-fast | 0.14 | python3-pyserial-asyncio-fast | 0.14 | in image |
| python-streaming-form-data | 2.1.0 | python3-streaming-form-data | 2.1.0 | in image |
| python-tornado | 6.5.5 | python3-tornado | 6.5.7 | in image |
| python-typing-extensions | 4.15.0 | python3-typing-extensions | 4.15.0 | in image |
| python-watchdog | 6.0.0 | python3-watchdog | 6.0.0 | in image |
| python-wrapt | 2.0.1 | python3-wrapt | 2.1.2 | in image |
| python-yarl | 1.22.0 | python3-yarl | 1.23.0 | in image |
| python3 | 3.14.5 | python3 | 3.14.10 | in image |
| readline | 8.3 | readline | 8.3 | in image |
| rt-tests | 2.8 | rt-tests | 2.10 | in image |
| skeleton-init-common | - | base-files | 3.0.14 | in image - base-files + kiln-image links |
| skeleton-init-sysv | - | buildroot-initscripts | 1.0 | in image - buildroot-initscripts-skel (rcS, rcK, fstab) |
| sqlite | 3.51.3 | sqlite3 | 3.51.3 | in image |
| stm32flash | 0.7 | stm32flash | 0.7 | in image |
| sudo | 1.9.17p2 | sudo | 1.9.17p2 | in image |
| tzdata | 2026b | tzdata | 2026f | in image |
| urandom-scripts | - | buildroot-initscripts | 1.0 | in image - buildroot-initscripts (S01seedrng) |
| ustreamer | 6.52 | ustreamer | 6.52 | in image |
| util-linux | 2.41.4 | util-linux | 2.41.6 | in image |
| util-linux-libs | 2.41.4 | util-linux | 2.41.6 | in image |
| wireless-regdb | 2026.05.30 | wireless-regdb | 2026.09.03 | in image |
| wpa_supplicant | 2.11 | wpa-supplicant | 2.11 | in image |

### Milestone A findings: which are Kiln Buildroot bugs too

Checked against the Buildroot reference image (cd1fcffe) and the Kiln tree (0aa75ff0).
**Yocto-only** (Kiln's Buildroot images are fine): no log daemon (Buildroot runs syslogd/klogd),
os-release incomplete and no /etc/os-release, no /etc/services or /etc/protocols, the
recovery BusyBox with the system's fragments, the whole util-linux in the recovery, liblzma/
libzstd, the kernel rebuilt at each Kiln commit. These came from the Yocto port, not Kiln.

**Also in Kiln's Buildroot images:**

1. **Build stamp files in the Neptune image** (3,733,389 B of .stamp_*/.files-list* in /):
   buildroot/package/neptune4max-system/neptune4max-system.mk copied `$(@D)/.`.
   **Already fixed** in Kiln 32466854 (copies only `$(@D)/*`); the reference image predates it.
2. **Stray host-Python caches in the images** (Neptune image:
   /usr/libexec/neptune/__pycache__/board-notescpython-313.pyc, 10,498 B, and
   /usr/share/ad5x/plugins/nozzle-guard/extras/__pycache__/ad5x_nozzle_guard.cpython-313.pyc,
   18,158 B; the plugins path is the same in the AD5X and Creator 5 images). Cause: the
   builder's host tests import scripts straight from the tree with its Python 3.13
   (tools/test_neptune_board_notes.py:36 SourceFileLoader, tools/test_nozzle_guard.py:16
   spec_from_file_location), which writes __pycache__ beside them in the tree; the next build
   copies the folders whole: buildroot/package/klipper/klipper.mk:92 (`cp -r
   $(KLIPPER_AD5X)/plugins/.`) and neptune4max-system.mk (rootfs/ copy).
   buildroot/board/common/post-build.sh:67-69 removes __pycache__ only under the Python
   library. Fix (any one): `PYTHONDONTWRITEBYTECODE=1` for the test runs in
   tools/autobuild.sh, or `sys.dont_write_bytecode = True` in those tests; and/or
   post-build.sh removes every __pycache__ in the target outside the Python library (they
   are never read: other Python version, and the files are not modules on sys.path).
3. **Test failure on both: "display_connector started again by its supervisor after it exits
   (no screen)"** (buildroot/board/neptune4max/test/qemu-image-test.sh:142). Under QEMU
   there is no screen; display_connector's display.py logs "No baud rate suited" and keeps
   retrying inside the process, so it never exits and the supervisor's "=== display exited"
   line never comes. Either the check expects an exit that display_connector doesn't do (fix
   the check: accept the retry log line), or Kiln wants it to exit after failed probes (fix in
   the display_connector package/patch). Owner/Kiln decision; it fails the same on the
   Buildroot reference build.
4. **Possible test race (seen once, on Yocto t3, not seen since)**: "boot confirmed
   (BOOTCOUNT=0, SLOT=a)" (qemu-image-test.sh:117) failed while the check at :110 had the
   boot partition mounted read-only over SSH at the same moment S98's confirm wanted to
   write it. The same order runs on Buildroot images; a wait for the confirm before :110
   (or wait_state first) would close it. Low priority, unconfirmed on Buildroot.
   **Update 2026-12-15, cause proven, a Kiln bug in the image too (not only the test):**
   neptune-bootstate (buildroot/package/neptune4max-system/rootfs/usr/bin/neptune-bootstate)
   mounts the boot partition on one shared folder, $NEPTUNE_RUN/bootfs-rw, for every call.
   Concurrent calls unmount each other's mount and then read an empty folder, so they get the
   defaults SLOT=a, TRY= (and writes fail "cannot mount"). Measured on the Yocto image in
   QEMU: three loops of `neptune-bootstate show` at once, 65-72 of 100 answers wrong, plus
   "umount: Device or resource busy" and "mount ... failed: Device or resource busy". On the
   upgrade test run (t10) it struck S98's printer-health (its bootstate() read no TRY while
   the test's wait_state polled `show` over SSH every 2 s). printer-health took the boot for a
   normal one: slot b never confirmed, no reboot, no boot.log line. That failed "slot b
   confirmed", "printer stack confirmed the update" and the four checks of the carried
   recovery write that wait for the confirm. A run of the same image without the polling
   confirmed in 4 s. On a printer the same race needs two callers at once (e.g. Fluidd's
   boot_recovery or an SSH user during S98). Fix: one mount folder per call (`mnt=$(mktemp
   -d $NEPTUNE_RUN/bootfs.XXXXXX)`, removed after umount) or an `flock` on
   $NEPTUNE_RUN/bootstate.lock around read_state/write_state.

### Build times (Tower, 12 threads, nice 19 / ionice idle; measured)

| Run | Wall | Tasks run |
|---|---|---|
| clean cold build, **offline**, empty sstate + TMPDIR + DL_DIR (kas/cold.yml; sstate summary 0% match) | **2812 s** | 6867 of 8141 (the recovery reuses the sstate the same build made) |
| empty TMPDIR and DL_DIR, sstate kept, offline (kas/offline.yml) | **186 s** | 286 of 8122 |
| no change | **55 s** | 0 |
| one changed Kiln script (comment line in S99neptune-boot-ok) | **247 s** | 25 (55 s of it the reparse a new Kiln commit forces; system do_rootfs 61 s, recovery do_rootfs 32 s) |
| one changed Python package (pyserial, kas/trial-pychange.yml) | **251 s** | 65 |

### Offline proof (owner item 4)

**Passes.** The clean cold build above ran on the internal docker network
`kiln-yocto-offline` (no route out; only the hash server) with `BB_NO_NETWORK = "1"`, an
empty DL_DIR and every source from the storage-pool mirror
(<source mirror>, 256 files, 3.6 GB, read-only in builds), and
built the complete Neptune image and recovery. Nothing reached the network: no
NetworkAccess errors, and the network has no route. kas found every repo already at its
pinned commit (the Kiln tree from the local bare mirror over file://).

What it took (each found by a failing run):
- The populate run reads local sources through file:// premirrors, which leave symlinks
  into the scratch downloads: scripts/fill-mirror.sh copies the real files.
- Git sources read through a `git:///scratch/downloads/git2/...` premirror got tarballs
  named after that path (git2_scratch.downloads.git2.*), which an offline fetch never looks
  for (python3-pybind11-native failed first): fill-mirror.sh makes the tarballs under the
  upstream names from the clones (11: moonraker, display_connector, ustreamer, pybind11,
  Pillow, mmc-utils, rt-tests, patchelf, lz4, numactl, squashfs-tools).
- kas writes local_conf_header sections in key order; neptune4max.yml's key sorted after the
  overlays' `90-*`, so the recovery's TMPDIR override never took effect (the offline fetch
  skipped the recovery's sources because their stamps were in the normal recovery TMPDIR).
  Key now `20-neptune4max`.
- A fetch-all (`--runall=fetch`) with sstate present skips the fetch of anything sstate
  covers (sphinx/docs native tools, mmc-utils, pv...), so only a build with empty sstate
  proves the mirror is complete: that is the cold build above.
- A new package needs the populate + fill step before the next offline build (netbase,
  2026-12-15: fetched from upstream once by the populate run).

Mirror workflow (the overlays take any machine file first, since 2026-12-15):
`scripts/tower-build.sh build kas/neptune4max.yml:kas/populate-mirror.yml -- --runall=fetch
kiln-neptune4max-emmc mc:recovery:kiln-image-neptune4max-recovery`, then
`scripts/fill-mirror.sh`. Offline: `KILN_YOCTO_NET=kiln-yocto-offline scripts/tower-build.sh
build kas/neptune4max.yml:kas/offline.yml` (or kas/cold.yml in place of offline.yml).

### Update files

Kiln's Neptune release steps (tools/release.sh: SHA256SUMS check, vendor-free check,
update.squashfs; with INSTALL=1 the .xz and the install kit) are wrapped in
scripts/n4m-release-files.sh. Run on the cold build's output (INSTALL=1): SHA256SUMS checks
pass, vendor-free CLEAN (system 6068 files, kit 5), and it makes
kiln-os-v1.3.0-yocto-trial-neptune4max-update.squashfs (68,145,152 B),
-install.img.xz (146,206,688 B) and -install-kit.zip (68,749 B: README, kiln-emmc, the two
mainboard firmware files). These are the Neptune's update files (no .swu on the Neptune;
make_swu.sh is the AD5X's).


## Package upgrades to Kiln's Buildroot versions (owner decision, 2026-12-15)

Version recipes in meta-kiln, each based on Wrynose's own recipe, pinned with
PREFERRED_VERSION in kiln.conf: dropbear 2025.89 -> 2026.91, OpenSSL 3.5.9 -> 3.6.2, nginx
1.28.3 -> 1.30.2, curl 8.19.0 -> 8.20.0, libusb 1.0.29 -> 1.0.30, libcap 2.77 -> 2.78,
ncurses 6.6 -> 6.6.20251231 (the parity table's only other older row; Klipper, Moonraker,
display-connector and the MCU firmware are the same commits). Sources: Buildroot's .hash
sha256s. Licence md5s checked (nginx LICENSE: copyright years only). Backports whose upstream
commit is in the new release (checked with git merge-base against the release tag, not by
reverse-applying) dropped: dropbear 5, curl 11, nginx 6, libcap 1, libusb 1. curl
CVE-2026-8932/-8927/-9079/-9546-02/-92388-1 rebased onto 8.20.0.

### Build rounds (bitbake -k; one fix batch per round)

| Round | Wall | Failed | Cause | Why not caught in an earlier round |
|---|---|---|---|---|
| 1 | 1782 s | 4 tasks, one cause: curl do_patch (target, native, recovery x2), QA "Fuzz detected" | CVE-2026-11586 (lib/ws.c, fuzz 2) and CVE-2026-8925 (docs/INTERNALS.md, fuzz 1) | First round. My apply checks before the build used patch's default fuzz 2; OE fails on any fuzz. The other six packages and every task not behind curl built. Fix: both refreshed, whole series rechecked with -F0 |
| 2 | 147 s | 4 tasks: curl do_configure, unknown option --without-librtmp | PACKAGECONFIG[rtmpdump] copied from Wrynose's 8.19.0 recipe; 8.20.0 dropped librtmp (OE's own 8.20.0 upgrade removed the line) | configure runs only after do_patch passes; -k can't get past a failed task of the same recipe. It could have been caught before round 1 by comparing with the upstream upgrade recipe; that comparison was done for all seven recipes after this round (no other missed change) |
| 3 | 135 s | 4 tasks: curl do_compile, implicit declaration of Curl_auth_digest_cleanup in lib/url.c | My library-only CVE-2026-8927 rebase: upstream's url.c includes vauth/vauth.h from an earlier commit not in 8.20.0 | compile runs only after configure passes. Fix: the include added; then target and native curl compiled with make -k in the build container to collect any other errors in one pass: none |
| 4 | 320 s | none: 8141 tasks | | 3 warnings, not from the upgrades: empty overlay folders (printer_data, root/.ssh) have no checksum |
| 5 | 1706 s | none: 8141 tasks | ncurses PV 6.6+20251231 gave packages "6.6+202512310+da68e51760" (the git fetcher appends 0+rev when PV has a '+'): renamed 6.6.20251231 (Buildroot's CPE form); and the test fixes below | cosmetic; seen in the round-4 manifest |

### Test step after round 4 (12:09 local, 7474 s, rc=1): not a test of the image

- What failed: QEMU never started. qemu-system-aarch64 from `bitbake build-sysroots` could
  not load libepoxy.so.0: the sysroot components libepoxy-native, mesa-native,
  mesa-tools-native and virglrenderer-native were empty. The image build doesn't depend on
  qemu-system-native, so nothing rebuilt them, and build-sysroots stages only what is built.
  How they were emptied is not proven: round 1's log has failed setscene tasks for native
  recipes. serial.log stayed empty. Vendor-free check CLEAN (6068 files); boot-script test
  0/19 checks passed; image test 16 passed / 100 failed (the 16 check things that need no boot
  or test for absence).
- Why 2 hours: the wrapper only checked that the tools are on PATH, not that they run. Kiln's
  qemu-image-test.sh does not stop at the first failed boot. It runs every check, and each
  waits up to its own limit (SSH and boot-state waits 300 s, in-check loops 90-150 s), so 100
  checks with nothing booted added up to 7474 s.
- Fixes (scripts/qemu-image-test.sh, fff10aa and d289c52): QEMU and mkimage must run
  (`--version`/`-V`), otherwise exit 2 at once. The test step first builds
  `qemu-system-native qemu-helper-native` (restores the missing components), then
  build-sysroots. Kiln's test runs under `timeout 1800` (good runs: 809-862 s), prints when
  the timeout stopped it, and the Kiln test itself is unchanged.

### Tests after round 5 (Kiln 0aa75ff0, upgraded packages)

- t10 (2196 s with natives + build-sysroots): QEMU natives restored and run. Vendor-free
  CLEAN (6068), boot script 19/19, image test 99 passed / 7 failed, then stopped by the
  1800 s timeout in the carried-recovery section. The 7: display_connector (known, fails
  on Buildroot too), and six that all come from Kiln's neptune-bootstate mount race
  (Milestone A finding 4, now proven): slot b never confirmed, so "slot b confirmed",
  "printer stack confirmed the update" and four carried-recovery checks failed. Not from the
  upgrades: Python's hashlib/ssl load on the image (OpenSSL 3.6.2), and a QEMU run of the
  same image without the test's polling confirmed slot b in 4 s.
- t11 (same image, test only, 808 s): vendor-free CLEAN (6068), boot script 19/19,
  **image test 117 passed / 1 failed** (display_connector only): the same as before the
  upgrades and as Buildroot.
- Kiln 78cf80d5 (flock around neptune-bootstate's read-modify-write): build 249 s (8141
  tasks, clean); t12 (866 s with natives + build-sysroots): vendor-free CLEAN (6068), boot
  script 19/19, **image test 117 passed / 1 failed** (display_connector only), the slot b
  confirm checks pass with no change to the test.
- Source mirror: populate (fetch-all) + fill-mirror.sh: missing=0, 262 files (+6), 3.6 GB.

### Sizes and file diff after the upgrades (Kiln 78cf80d5)

| | before (milestone A) | after | |
|---|---|---|---|
| system squashfs as built | 68,145,152 | 68,202,496 | +57,344 B |
| repacked, zstd 19 (Buildroot 65,769,472) | 68,038,656 | 68,091,904 | +3.5% over Buildroot (was +3.4%) |
| repacked, zstd 15 (Buildroot 66,342,912) | 68,612,096 | 68,669,440 | |
| system tree uncompressed | 177,125,757 B, 6696 entries | 177,325,731 B, 6696 entries | +199,974 B |
| recovery cpio.zst | 4,945,548 | 4,948,022 | +2,474 B |
| neptune4max-emmc.img.zst | 146,829,577 | 146,940,747 | +111,170 B |

File diff (scripts/sqdiff.py): against the pre-upgrade image no entry added or removed (6642
normalised entries in both); sizes changed only in libcrypto (+129,840 B, OpenSSL 3.6),
dropbearmulti (+65,536 B), the recovery uInitrd (+2,474 B), nginx (+1,432 B),
neptune-bootstate (+283 B, Kiln's flock fix), nginx's index.html (+281 B) and libcurl
(+128 B). Against Buildroot: the same counts as milestone A (5789 in both, 326 only in
Buildroot, 853 only in Yocto); the explanations in the file-by-file section above still hold.

## AD5X image (part B, 2026-12-15)

Four helpers write the AD5X pieces on branches ad5x-rust, ad5x-kernel, ad5x-bootloader
and ad5x-image; the lead merges them and builds. Each round is `bitbake -k kiln-image-ad5x`
after the mirror fill. Owners: R = rust, K = kernel, B = bootloader, I = image.

### Build rounds

| Round | Merged before it | Wall | Tasks | Failed | Failures (owner: first error) |
|---|---|---|---|---|---|
| 1 | baa77af, ef7a8e0, f6c03ec, 9d449ee, cfd3584 (Rust masked) | 1291 s | 7026 | 10 | K1 vDSO C23; K2 chainload `openssl/bio.h`; B1 U-Boot -mips32r5 vs mips32r2; I1 swupdate openssl; I2 helixscreen checksum; I3 kiln-system ad5x-fbstream.c (Kiln side, fixed in bc5d2d63); I4 Pillow _imagingft; I5 flashforge features.toml; R parse error: dash in the kiln-cargo class name |
| 2 | 5c4c5f4, a7a5a97, b526397, 6b32a34, e326a03, 86932c5, 275e0b7, Kiln bc5d2d63, mask dropped | 310 s | 7192 | 5 | R2/R3 already-stripped QA on kiln-host, kiln-agent, kiln-metadata; I2b helixscreen "no apply block in mk/patches.mk"; I4b font "cannot open resource"; I5b "no folder platform/x2600/" |
| 3 | d3651bb, 61e6d7f | 587 s | 7222 | 1 | I: helixscreen do_compile: after "Build complete", the compile_commands merge refuses with "2054 of 2054 .ccj fragments under build/mips are unreadable" (mk/rules.mk:113) |
| 4 | 0ba75e2 | 937 s (fetch 89 s, build rest) | 7226 | 2 | I: helixscreen do_package_qa: "File /usr/lib/helixscreen/bin/helix-screen in package helixscreen doesn't have GNU_HASH (didn't pass LDFLAGS?) [ldflags]" (TARGET_LDFLAGS has HELIX_LDFLAGS only, not the build's LDFLAGS `-Wl,-O1 -Wl,--hash-style=gnu -Wl,--as-needed -Wl,-z,relro,-z,now`); I: recovery do_rootfs: kiln_recovery_rootfs "root-default: no .../rootfs/etc/shadow" (round 3's recovery had dbus-1 and shadow-base; with wpa_supplicant without D-Bus neither is installed and nothing writes /etc/shadow) |
| 5 | 22b91b9 | 306 s | 7251 | 1 | I: helixscreen do_package_qa: the same GNU_HASH [ldflags] error. Not the new flags failing: round 5's do_compile ran no compile or link step (0 [CXX]/[CC] lines; build/mips/bin/helix-screen still from round 4, 18:07:56). The recipe builds in the source tree (S, no cleandirs) and make does not relink when only TARGET_LDFLAGS changes |
| 6 | 7d21a99 | 1821 s | 7226 | 0 | clean. After it: build-sysroots ok; ad5x-release-files.sh stops at "zip not installed in this container" (zip is in the native sysroot, not in the kas image); Kiln's binfmt.sh registered qemu-mipsel (owner-approved); ad5x-test.sh stops at "bwrap not installed"; bwrap installed by hand in a throwaway container cannot create namespaces (Kiln's builders run --privileged) |
| 7 | 3cbd043, df03977, mainline in KILN_AD5X_KERNEL_PACKAGES | 27 s | parse | parse | K: linux-kiln-ad5x-mainline_7.3.4.bb does not parse: NotImplementedError('$((') on `top=$(( ($1 & 0x1fffffff) + $2 ))`. bitbake's shell parser (pysh) has no arithmetic expansion at all; no oe-core class uses it. Fixed in ca85cfe; scripts/shcheck.py now checks every shell function before a round |
| 7b | the same, mainline recipe masked (kas/mask-mainline.yml, since dropped) | 733 s | 7226 | 0 | clean. Release files made and vendor-free. ad5x-test.sh stops at its binfmt check: binfmt_misc is not mounted inside the container and runc refuses a bind under /proc; Kiln's tools/qemu_stock.sh reads /proc/sys/fs/binfmt_misc/qemu-mipsel itself and runs bwrap with --proc /proc, which Docker's masked /proc refuses with the owner's seccomp/AppArmor opt-out. Stopped there as the owner asked |
| 8 | ca85cfe, mask dropped; shcheck 0/114 before | 488 s | 7253 | 0 | clean; release files made, check_vendor_free CLEAN (system 5935 files, recovery 241, kit 12) |
| 9 | b5497f2, c2a4449; shcheck 0/114 | 443 s | 7253 | 0 | clean; release files as round 8 (same sizes), check_vendor_free CLEAN |

Failures that could only show after earlier fixes: the round 2 helixscreen, font and
platform-folder errors sat behind the round 1 errors in the same recipes (patch →
configure → compile). The round 3 helixscreen failure comes after its whole compile
finished. The system image, its update file and the image tests depend on helixscreen,
so they have not run yet. Round 4: both failures show only after round 3's fixes
(helixscreen packaging needs its compile to pass; the missing /etc/shadow comes from the
recovery trims). No image came out in round 4, so no sizes and no tests.
Round 5: the stale helix-screen could only show once round 4's flag change was in. The
recovery image came out; the system image, release files and tests wait on helixscreen.

### Round 6 images against the slot and Buildroot (measured)

| Image | Yocto | Buildroot v1.3.0-rc4 | Notes |
|---|---|---|---|
| System squashfs (LZO, 128 KiB) | 90,984,448 | 93,974,528 | -2,990,080 (-3.2%); 13,873,152 B under the 104,857,600 B slot |
| Recovery squashfs (LZO) | 8,540,160 | 8,503,296 | +36,864 (+0.4%); round 5 was 8,757,248 |

System file by file (sqdiff.py): 6541 entries in both (file bytes BR 840,880,619, Yocto
843,753,475), 297 only in Buildroot (10,253,941 B), 801 only in Yocto (6,981,133 B; 559 of them
zoneinfo). The biggest Buildroot-only item is a second kernel, /usr/lib/ad5x/kernel-mainline/
xImage (5,551,568 B) with its release file: the Yocto image has only kernel66/ (xImage
5,861,440 vs Buildroot's 5,738,560). Without it the Yocto system image is the larger one.
Other Buildroot-only: legacy.so (ossl-modules), libncurses/libform (Yocto: libtinfo),
libevent_core/extra, libnl-nf/xfrm/idiag, pycparser's ply and yacctab, pyserial's tools and
Windows/Java backends; sudo's plugins are under /usr/libexec/sudo there, /usr/lib/sudo here.
Biggest common deltas: wpa_supplicant +2,275,820, libsqlite3 +477,012, NetworkManager
+327,648, libjpeg +276,804, helix-screen -481,988; busybox, ip, dropbear, mke2fs, fsck.ext*,
mkfs.ext* differ by alternatives (real file under another name). The Rust binaries are the
round 3 sizes. Recovery: 565 in both, 68 only in Buildroot, 55 only in Yocto.

### Round 9: Kiln's AD5X tests (measured)

Images as round 8 (system 95,055,872 B, recovery 8,540,160 B). In kiln-testbuild under the
owner's rules (idle check and lock as a separate step first, Kiln bc5d2d63 from the local
mirror, outputs copied in, only logs kept in <test builder>/yocto-tests/r9).
ad5x-test.sh ran unchanged; paths adapted by layout only: $T/sysroots/.../python3-native/
python3 is the builder's own python3 (Pillow 11.1.0 with FreeType, as Kiln's builder runs
these tests), the Yocto build's Noto fonts copied in, DL holds the Moonraker git2 tarball.
Full run 1582 s: image FAIL, the six other steps PASS. The image failure was
test_progress.sh's two "ends within 1 s" checks: kiln-testbuild's pid 1 is `sleep infinity`,
which never reaps, so the exited ad5x-fb-progress helper stayed a zombie and `kill -0` still
found it (kiln-builder's pid 1 is a bash loop, which reaps). The image step again under
scripts/reaper.py (a child subreaper that reaps orphans, as an init does; no test changed),
215 s: PASS.

| Step (scripts) | Yocto r9 | Buildroot rc5 (20261214-145921) |
|---|---|---|
| image: test_image, test_fb_show, test_boot_logo, test_progress, test_recovery_pins | PASS (all five, under the reaper) | ok |
| moonraker: test_moonraker.sh | PASS | ok |
| moonraker-py: test_moonraker_dbus, _readonly, _metadata | PASS (Moonraker tarball from git2, hash-checked) | ok |
| wizard: test_wizard.sh | PASS | ok |
| mcu: test_mcu, test_ifs_flash, test_flash_tools | PASS | ok |
| recovery: make_swu.sh + test_recovery.sh | PASS | ok |
| root-password-images: test_root_password.sh on both targets | PASS | ok |

### Round 8 images, release files and Kiln's tests (measured)

System squashfs with both kernels 95,055,872 B: 9,801,728 B under the 104,857,600 B slot,
Buildroot 93,974,528 (+1,081,344, +1.2%). Mainline xImage 5,664,384 B (Buildroot 5,551,568:
+112,816). Recovery 8,540,160 B. sqdiff.py system: 6544 in both, 294 only in Buildroot
(5,371,898 B), 242 only in Yocto (6,555,884 B). Release files: update.swu 95,064,576 B,
update.zip 95,056,710, install.zip 105,559,375, rescue.zip 307,782.

Tests (owner: in kiln-testbuild, privileged, idle check + its /work/.autobuild.lock held;
folder <test builder>/yocto-tests/r8, Kiln bc5d2d63 from the local mirror, the
round 8 outputs copied in; only logs kept). scripts/ad5x-test.sh, 1307 s:

| Step | Yocto r8 | Buildroot rc5 (run 20261214-145921) |
|---|---|---|
| image | FAIL: test_image.sh "network: /usr/share/dbus-1/system.d/wpa_supplicant.conf missing" (Yocto puts it in /etc/dbus-1/system.d); test_fb_show, test_boot_logo, test_progress, test_recovery_pins not reached (&& chain) | ok |
| moonraker | PASS | ok |
| moonraker-py | FAIL: test_moonraker_dbus 29/29 passed, test_moonraker_readonly skipped (root), test_moonraker_metadata: Kiln's patch 0001 does not apply. The test wants the unpatched tarball (buildroot/dl/moonraker/), falls back to an already-patched build tree; the test setup, not the image. First run also hit quilt's dangling patches/ links in the copied source (my copy; rerun without them) | ok (moonraker-dbus, -readonly, -metadata) |
| wizard | PASS | ok |
| mcu | PASS | ok |
| recovery | PASS | ok |
| root-password-images | PASS | ok |

### Round 7b images and release files (measured; mainline kernel masked)

System squashfs 89,399,296 B (Buildroot 93,974,528: -4,575,232; 15,458,304 B under the slot),
without the mainline kernel (Buildroot's kernel-mainline/xImage is 5,551,568 B). Recovery
8,540,160 B (Buildroot 8,503,296: +36,864). sqdiff.py system: 6541 in both, 297 only in
Buildroot (10,923,477 B, of which kernel-mainline 5,551,579), 242 only in Yocto (6,555,884 B;
round 6: 801, the zoneinfo layout now matches). wpa_supplicant no longer differs.
Release files (unsigned, check_vendor_free CLEAN on both images and the rescue kit):
kiln-os-v1.3.0-yocto-trial-update.swu 89,408,000 B, -update.zip 89,400,134 B,
-install.zip 99,902,799 B, -rescue.zip 307,782 B, SHA256SUMS.

binfmt after Kiln's binfmt.sh (owner-approved): the entry points at
<appdata>/qemu-binfmt/qemu-mipsel-static, flag F; it replaced
/usr/bin/qemu-mipsel-static, flag F. kiln-builder and kiln-testbuild run the same
binfmt.sh (sha256 8eca9c0d...) and have no <appdata>/qemu-binfmt inside, so they
take its fallback branch, which accepts both interpreters: they leave the new entry alone
(exit 0); with flag F the kernel holds the interpreter open, so it runs in every container.

### Round 5 recovery against Buildroot's (measured)

kiln-image-ad5x-recovery squashfs-lzo 8,757,248 B vs Buildroot recovery.squashfs 8,503,296 B
(+253,952, +3.0%); round 3 was 13,283,328. Both LZO, 128 KiB blocks; 651 vs 659 inodes.
scripts/sqdiff.py: 565 entries in both (file bytes BR 18,973,331, Yocto 19,029,547), 68 only in
Buildroot, 72 only in Yocto. Several of the big "only" entries are the same program under
another name (Yocto's alternatives: busybox.nosuid/busybox.suid, dropbearmulti, the
*.e2fsprogs names, fsck.ext*/mkfs.ext* as real files). Programs and libraries only in
Buildroot: libnl-route/nf/xfrm/idiag, libudev, libgcc_s, libatomic, mbedTLS's libp256m and
libeverest, the lzo example programs. Only in Yocto: debugfs, e2image, e4defrag,
e2initrd_helper, flock, fatlabel, ttyrun, libnsl, libnss_compat, libBrokenLocale,
/etc/dbus-1/system.d/dbus-wpa_supplicant.conf.

### Round 3 outputs (measured)

- Recovery: kiln-image-ad5x-recovery squashfs-lzo is 13,283,328 B. Buildroot's
  recovery.squashfs is 8,503,296 B. Not compared file by file yet.
- Kernel: xImage-ad5x-6.6 is 5,861,440 B (6.6.18, a98c2e1f22).
- Rust, installed binaries (pkgdata) vs Buildroot v1.3.0-rc4 system.squashfs:
  kiln-host 5,770,636 vs 5,770,496 (+140); kiln-agent 264,368 vs 264,232 (+136);
  kiln-metadata 657,716 vs 657,576 (+140).
- buildpaths QA: no QA issue in the kiln-host or kiln-metadata do_package_qa logs. The
  -dbg packages (kiln-host 6,574,888 B, kiln-agent 267,500 B, kiln-metadata 730,488 B)
  hold 0 strings with /scratch/ or /home/; source paths are /usr/src/debug.
- Mirror after round 3: 349 files, 7.0 GB, missing=0.


## Neptune confirmation after the AD5X work (2026-12-16)

Current main (Kiln bc5d2d63, every shared change of 2026-12-15), shcheck 0/114. Build 280 s
(8155 tasks, 7741 not rerun, clean). Test as t12 (natives, build-sysroots,
qemu-image-test.sh), 936 s: vendor-free CLEAN (6068), boot script 19/19, **image test 117
passed / 1 failed** (display_connector only, as t11/t12 and Buildroot).

System squashfs 68,202,496 B, the same size as the Kiln 78cf80d5 build; 6696 entries as
milestone A. Baseline: milestone A's update.squashfs (work/n4m-release, 68,145,152 B); the
78cf80d5 image itself was gone from deploy, pruned at 17:09 by OE's stale-output cleanup
(sstate ReachableStamps) during a `bitbake -n` after the Kiln pin moved.
Against milestone A, by name and size: no entry added or removed (S50crond still in the
system image after the crond split); renames libcap 2.77->2.78 (with libpsx), libusb
0.5.0->0.6.0; sizes as the upgrade section (libcrypto, dropbearmulti, nginx, index.html,
libcurl, neptune-bootstate) and the recovery uInitrd +2,647 (upgrade build: +2,474).
By content (sha256), 441 files, all explained:
- the package upgrades: OpenSSL users (libssl, libcrypto, curl, libcurl, git and its 145
  git-core hard links, kmod/libkmod, NetworkManager, wpa_supplicant/wpa_passphrase, Python's
  _ssl/_hashlib), ncurses (libncursesw, libtinfo), libusb (rp2040_flash), dropbear, nginx;
- Kiln pin: etc/kiln-version (COMMIT 0aa75ff0 -> bc5d2d63), etc/timestamp, etc/version,
  ad5x-fbstream (bc5d2d63's fix), neptune-bootstate (78cf80d5's flock);
- recovery: uInitrd (dropbearmulti, libtinfo, its neptune-release/timestamp/version dates),
  its SHA256SUMS and neptune-release;
- 267 .pyc (Klipper, Moonraker): hash-checked pycs, same source, 3 bytes differ inside: the
  build path stored in each file (co_filename): milestone A was the cold build under
  /scratch/tmp/cold, this one /scratch/tmp/kiln (k/c, i/o, n/d). Corrected 2026-12-16 (image
  helper); an earlier note here blamed marshal flags (reproducibility);
- boot/Image-7.3.4-neptune: same size, config and banner; 46,667 bytes differ. 26,396 are
  kernel_config_data (the gzip'd IKCONFIG: same text, other compressed bytes); the rest are
  pointer tables into the rodata behind it (592 symbols). The kernel was rebuilt at 14:33
  (the upgrades changed its native dependencies). Reproducibility item for step 3.

## AD5X rebuild times (2026-12-16, Tower, 12 threads, nice 19 / ionice idle)

| Case | Container wall | Tasks run | Notes |
|---|---|---|---|
| no-change rebuild of kiln-image-ad5x | **56 s** | 0 of 7253 | parse cache: 2 recipes parsed |
| one changed Kiln script (kas/trial-onechange-ad5x.yml: one comment line of S60ad5x-eboard, throwaway mirror branch) | **241 s** | 39 of 7253 (ad5x-system 16, system image 12, recovery image 8) | all 6034 recipes reparsed (new Kiln commit, ~58 s); system do_rootfs 56.9 s, recovery do_rootfs 39.8 s, image SBOM 11.5 s, rootfs SPDX 6.5 s |

The recovery image is rebuilt for a system-only script: KILN_COMMIT/KILN_DATE_EPOCH are in its
signature (as on the Neptune). End to end from the laptop (rsync, container start): 123 s and
306 s.

## AD5X reproducibility (2026-12-16)

kiln-image-ad5x at main (Kiln bc5d2d63) into empty TMPDIRs (kas/repro.yml: tmp/repro,
tmp/repro-recovery; sstate and the hash server kept): 415 s, 7253 tasks, 302 run. Compared
byte for byte with round 9's outputs (saved in work/r9-ref):

| Output | Result |
|---|---|
| xImage-ad5x-mainline (7.3.4) | identical; recompiled in this build (do_compile ran): reproducible |
| xImage-ad5x-6.6 | identical, but restored from sstate (no do_compile): not proven by this run |
| recovery squashfs | same size, 15 bytes differ: only /etc/ad5x-recovery-id (e0da7aa3ca0d2559 vs cbd1493592a18215); every other file, mode, owner and link the same |
| system squashfs | same size, 51,902,067 bytes differ (data after the first change moves): 279 files by content: 276 .pyc (Klipper 201, Moonraker 75) and the carried recovery (usr/share/ad5x/recovery/rootfs.squashfs, rootfs.id, rootfs.sha256); modes, owners, links the same |

Why:
- ad5x-recovery-id: Kiln's recovery post-build (board/common/recovery/content-id.sh) hashes
  every file of the tree in ROOTFS_POSTPROCESS_COMMAND. OE runs that before
  _uninstall_unneeded() (package manager data removed: opkg status with install times) and
  _run_ldconfig(), so the hash covers files that differ per build but are not in the image.
  Fix direction (image): compute the ID after OE's rootfs steps (e.g. IMAGE_PREPROCESS_COMMAND).
- .pyc: Kiln's board/common/post-build.sh compiles Klipper and Moonraker in the rootfs
  being built (`python3 -m compileall`), so every .pyc stores that build path (co_filename,
  under TMPDIR): another TMPDIR gives other bytes. Corrected 2026-12-16 (image helper's
  finding); an earlier note here blamed marshal reference flags. Fixed in f7718f0
  (kiln_pyc_paths: recompiled with -s ROOTFS -p /, fails if the rootfs path remains).
- The 6.6 kernel needs a forced recompile (bitbake -C compile) to prove df03977's gzip fix; the
  Neptune kernel's IKCONFIG blob differed between its two builds (Neptune section).

## Round 10: reproducibility proof (2026-12-16)

Merged 4c04b52 (gzip-native for the three kernels) and f7718f0 (recovery content ID over the
final tree; .pyc recompiled without the rootfs path). Step 1, normal builds: AD5X 384 s, Neptune
277 s, both clean. Kernels under 8 MiB: 6.6 xImage 5,861,440 (unchanged since round 9), mainline
5,666,896; Neptune Image 15,384,584 (U-Boot loads it; the chainload limit does not apply). No
/scratch/ or /work/ string in the AD5X system image; in the Neptune one only aiohttp's upstream
.hash files (GitHub CI's /home/runner/work/... path).

Step 2: kiln-image-ad5x into empty TMPDIRs at another path (kas/repro-kept.yml: tmp/repro2*,
kernel workdirs kept), -C compile of all three kernels, outputs kept (work/r10-s1 = step 1):

| Output | Result |
|---|---|
| recovery squashfs | identical (8,540,160 B): the content ID fix works |
| xImage 6.6 | identical; compiled from a clean folder in repro2: reproducible |
| Neptune Image | identical; compiled from a clean folder in repro2: reproducible |
| system squashfs | one file differs: usr/lib/ad5x/kernel-mainline/xImage (.pyc and all else identical) |
| xImage mainline | step 1 5,666,896 B vs repro2 5,666,752 B (repro2's two compiles identical) |

Mainline cause: the symbol set is the same; the first address that moves is
kernel_config_data_end. Step 1's kernel/config_data.gz in tmp/kiln's kept build folder is from
2026-12-15 19:45, before 4c04b52: make does not rebuild it when only the compressor changes
(22,286 B vs a fresh 22,297 B), and everything after it moves. A kernel built in a kept build
folder can carry stale generated files; repro2's fresh build is the reference. The native pigz
also differs between the TMPDIRs (138,216 B, 2026-12-14, vs 143,777 B, 2026-12-16). -C compile
in a kept folder reruns make there, so it only proves what make rebuilds.

Fix (merged d587335): do_configure[cleandirs] += "${B}" for all three kernels.
kernel_do_configure replaces base_do_configure, so kernels never had OE's clean-on-change; this
also stops a changed defconfig or fragment being ignored in a kept folder. The pigz binaries
differ but give the same compressed output (kernel helper), so they do not matter.

Re-proof: normal builds in tmp/kiln (AD5X 432 s, 60 of 7260 tasks run; Neptune 421 s, 59 of
8159 run; both clean, the kernels reconfigured from empty folders), compared with repro2:

| Output | Size | Result |
|---|---|---|
| xImage 6.6 | 5,861,440 B | identical |
| xImage mainline | 5,666,752 B | identical (config_data.gz now 22,297 B, fresh) |
| Neptune Image | 15,384,584 B | identical |
| system squashfs | 95,051,776 B | identical |
| recovery squashfs | 8,540,160 B | identical |

The AD5X system is reproducible byte for byte across TMPDIR paths. repro2 TMPDIRs and
work/r10-cmp deleted (7.3 GB); work/r10-s1 kept until the step 3 tests pass.

Step 3, tests on these images. AD5X in kiln-testbuild (idle check and lock as a separate step,
Kiln bc5d2d63 from the mirror, scripts/reaper.py from the start, timeout 5400 s; folder cleaned
to logs, 1.5 MB, in <test builder>/yocto-tests/r10): one full run, 1581 s,
**all seven steps PASS** (image, moonraker, moonraker-py, wizard, mcu, recovery,
root-password-images), the image step included this time, with no rerun.

Neptune qemu-image-test (natives 0, sysroots 0, 793 s): vendor-free CLEAN (6068), boot script
19/19, **116 passed / 2 failed**: display_connector (known) and, new, "p1 carries the
mainboard firmware for a microSD card". The files are on p1; the check greps `mdir -b`
output for three fixed name orders, and this build's FAT order (elegoo_k1.bin, X_4.bin,
README.txt) is not one of them. assemble.sh puts the folder on p1 in readdir order (unsorted),
so the order can change from build to build (the confirmation run passed). Not related to
the kernel or .pyc changes. Two Kiln-side points: the check should not depend on order, and
the boot vfat's directory order is not reproducible.

## Kiln 1ba48ea3: .pyc paths and Neptune FAT order (2026-12-16)

Kiln branch neptune-fat-order 1ba48ea3 (on pyc-build-paths 4a6eed97, on bc5d2d63):
post-build.sh compiles Klipper/Moonraker .pyc with -s/-p; Neptune boot/recovery FAT files
listed one by one, folder contents sorted; the firmware test checks the three names. Proved
on branch trial-kiln-1ba48ea3, then the pin merged into main (tower-build.sh now takes
KILN_REF from kas/common.yml's branch, as it takes the commit).

- AD5X build 239 s (20 of 7260 tasks run), clean. A trial-only class
  (pyc-paths-note.bbclass, not on main) logged before kiln_pyc_paths: **0 of 276**
  Klipper/Moonraker .pyc carry the build path, so kiln_pyc_paths recompiles nothing.
- AD5X system squashfs against round 10 (f52a7dd2): same size (95,051,776 B), new hash
  8cd45560. 5693 files on both sides, none added or removed, 0 metadata diffs, **0 of 1340
  .pyc differ**. Only the stamp files differ: etc/ad5x-release, etc/kiln-version (commit,
  date), etc/timestamp and etc/version (the Kiln commit time, 20261215220534 ->
  20261216074324), usr/lib/os-release, and the recovery it carries (rootfs.id,
  rootfs.sha256, rootfs.squashfs; inside it ad5x-recovery-id, timestamp, version). The
  recovery squashfs: the same three files, nothing else. The CHANGELOG does not ship.
- Neptune build 253 s (26 of 8159 run), clean. qemu-image-test (795 s): vendor-free CLEAN
  (6068), boot script 19/19, **117 passed / 1 failed** (display_connector only); p1
  firmware in sorted order (README.txt, X_4.bin, elegoo_k1.bin).
- Fresh Neptune build in empty TMPDIRs (kas/repro.yml, sstate kept; 502 tasks run, then
  -C deploy on kiln-neptune4max-emmc so assemble.sh ran there): boot FAT (67,108,864 B,
  e1dc711e), recovery FAT (134,217,728 B, b4f15595) and eMMC image (.zst 146,933,711 B,
  98639977; decompressed identical too) **identical** to tmp/kiln's. repro TMPDIRs deleted.

## Install pre-flight (2026-12-16, read-only on the printers)

AD5X (main, Kiln 1ba48ea3): update zip work/ad5x-release-1ba48ea3/kiln-os-v1.3.0-yocto-trial-update.zip,
95,052,614 B, sha256 df271f27...96aa, VERSION v1.3.0-yocto-trial. Users that own /data files
match Buildroot (root 0:0, klipper 101:103, www-data 33:33); dbus is OE's messagebus (102),
dialout 20 (Buildroot 18), OE's Debian list extra. LZO, kernel66, watchdog.conf, BusyBox
init with Kiln's rcS, dropbear links, Python 3.14, glibc 2.43. Carried recovery id
591fd942a2437d49 differs from the printer build's (0f0b938121894095): slot A is rewritten
after the first confirmed boot unless /data/ad5x/recovery-update.disable exists. Small
follow-up: S30dbus-daemon's pid file (/var/run/dbus-daemon.pid) is not OE's (/run/dbus/pid).
Way back: kiln-builder logs/20261213-145617/update-v1.3.0-rc4-test.20261213-145617.zip
(sha256 7ffefa5a...c1e1).

Neptune: the update squashfs had /boot/Image as a symlink (KERNEL_IMAGETYPE_SYMLINK);
Buildroot's is a regular file, and U-Boot's sqfsload is not proven on a link. Branch
n4m-boot-image-file (97ee299): a last rootfs step replaces the link by its file; rebuilt
squashfs differs from the old one only in /boot (same kernel bytes). File
work/n4m-release-bootfile/kiln-os-v1.3.0-yocto-trial-neptune4max-update.squashfs, 68,194,304 B,
sha256 a9525698...6f97. The printer's build (rc4+3) carries no recovery; the Yocto image
does (S99neptune-recovery-update), so p2 is rewritten after the first confirmed boot unless
/data/ad5x/recovery-update.disable exists. No b1ac25ac update file on the Tower; nearest:
a local rc4+4 build (3ab59c03, adds Wi-Fi) and the staged v1.3.0-rc4 release.

## Round 12: no user resolved on the AD5X (2026-12-16)

First AD5X install (Yocto system booted on the printer): SSH key refused, ports 80 and
7125 closed. Cause, from the image under qemu-mipsel: OE's /etc/nsswitch.conf (base-files)
says `compat` for passwd, group and shadow, and libnss_compat.so.2 is not in the image
(meta-ad5x's glibc bbappend puts it in the unshipped glibc-compat-libs). BusyBox `id root`,
`id klipper`, `id www-data` and Python's getpwnam all failed: dropbear refused root, nginx
stopped at `user www-data`, Klipper and Moonraker at `start-stop-daemon -c klipper`. The Yocto
recovery had the same fault. The Neptune image ships libnss_compat, so it booted.

Fix (branch nss-files, on n4m-boot-image-file):
- meta-kiln base-files bbappend: Kiln's nsswitch.conf, the Buildroot images' (all `files`),
  for every machine.
- classes/kiln-rootfs-smoke.bbclass (IMAGE_CLASSES, every Kiln image; task after do_image,
  before do_image_complete; lib/kiln/rootfs_smoke.py in its signature): under qemu-user,
  every NSS module nsswitch.conf names exists; root and every user the S-scripts and
  nginx.conf run as (start-stop-daemon -c, chown, su, nginx `user`) resolve by BusyBox `id`
  through the image's NSS, and every passwd/group entry by pwd/grp where the image has
  Python; every program the S-scripts run exists (bitbake's own shell parser; a rough scan
  with warnings only where pysh can't parse a script) and its libraries and interpreter load
  (the image's ld.so --list). Any problem fails the build. KILN_SMOKE_OPTIONAL lists the
  shared scripts' AD5X-only commands on the Neptune (called only behind checks).
- scripts/rootfs-smoke.sh: the same check on an unpacked tree or squashfs;
  scripts/ad5x-test.sh runs it as its first step, boot-smoke.
- Recovery bundles (AD5X and Neptune) copy from IMAGE_LINK_NAME: with a task between
  do_image and do_image_complete, do_image_complete can rerun alone, and IMAGE_NAME's time
  stamp then names no file (hit once on the AD5X recovery).

Check calibrated on six earlier trees: Buildroot AD5X system, AD5X recovery and Neptune
PASS; the faulty Yocto AD5X system FAIL (12 problems: compat/db/nis modules missing, root,
klipper, www-data unknown, every pwd/grp entry), Yocto AD5X recovery FAIL (9, root unknown),
earlier Yocto Neptune FAIL (5: OE's `db`/`nis` lines only).

Builds (12 threads): AD5X system, recovery and release files rc 0; smoke PASS (system: 42
S-scripts, 3 users, 129 programs, 66 binaries; recovery: 20, 1, 74, 31). Neptune 292 s,
rc 0; smoke PASS (system 41, 3, 122, 64; recovery 14, 1, 45, 21). Vendor-free CLEAN (AD5X
5935 / 241 / 12, Neptune 6068).

| File | Size | sha256 |
|---|---|---|
| AD5X system squashfs | 95,051,776 B | c03c766a... |
| AD5X recovery squashfs | 8,540,160 B | e3107299... |
| work/ad5x-release-nss/kiln-os-v1.3.0-yocto-trial-update.zip | 95,052,614 B | bd7205c2bfbdf9f3db982ded82b08db200e268d6d81b7906d15b89f40669d130 |
| work/ad5x-release-nss/kiln-os-v1.3.0-yocto-trial-update.swu | 95,060,480 B | 9df49fc3b61c09ce8c5dad535376c6e5e2d44d7e2e435a5b9a3990b0187faae4 |
| work/ad5x-release-nss/kiln-os-v1.3.0-yocto-trial-install.zip | 105,555,279 B | 0a64f7de12ef86c2a9b6debc378f0daa4ca8415fe90dfeb2dfb4e3f2ade9c1d8 |
| work/ad5x-release-nss/kiln-os-v1.3.0-yocto-trial-rescue.zip | 307,782 B | ce824f47011243769c06e35177b32580731bdf822b5ea35c92fff1efbe00a629 |
| work/n4m-release-nss/kiln-os-v1.3.0-yocto-trial-neptune4max-update.squashfs | 68,194,304 B | b8d34cbca8839d54cb28e1ef77567e96f2b66d9b64d73d19e57f07749ce27019 |

Pre-flight (AD5X): zip SHA256SUMS OK, zip squashfs == deploy image, carried recovery ==
deploy recovery (id 8915e92aeceb4def). Both images: passwd/group/shadow `files`, libnss_files
and libnss_dns only; under qemu `id root` 0:0, `id klipper` 101:103 (tty, dialout),
`id www-data` 33:33, messagebus 102 (system); Python getpwnam klipper (101, 103). Against
the previous trial build: system 4 of 6829 entries differ (etc/nsswitch.conf and the
carried recovery's squashfs, id, sha256), recovery 2 of 639 (etc/nsswitch.conf,
etc/ad5x-recovery-id). The release zips' hashes change per run with identical squashfs
(packaging time stamps).

Why Kiln's AD5X test steps passed: none boots the image or runs its start scripts. They
run the image's programs directly under qemu-user in Kiln's bwrap sandbox
(tools/qemu_stock.sh) as the sandbox's uid (or uid 0 with -R), never through a name lookup:
Moonraker is started as a program, not by `start-stop-daemon -c klipper`; no nginx with its
`user` line; no dropbear login. test_image.sh checks files and contents; passwd/group lines
were all present. On Buildroot images nsswitch was always `files`, so no test looked at NSS.

The test that would have caught it: ad5x-test.sh's new first step, boot-smoke (rootfs-smoke.sh
on the main and recovery trees). On the faulty earlier build it fails (system 12 problems,
recovery 9, exit 1); the build-time task fails the image the same way.

Tests (kiln-testbuild, idle check first, flock -n, reaper.py, timeout 5400 s, Kiln 1ba48ea3
from the mirror; folder cleaned to logs, 1.5 MB, <test builder>/yocto-tests/r12):
one run, 1318 s, **all eight steps PASS** (boot-smoke, image, moonraker, moonraker-py,
wizard, mcu, recovery, root-password-images), no leftover processes. Not exercised: a
missing-library failure in the ld.so --list part (no faulty image to try it on).

## Reproducible release archives (2026-12-16)

Two release runs from the same images differed only in metadata: zip entry order (folder
read order), dates and Info-ZIP extra fields (time, uid/gid); the .swu cpio's inode numbers and
mtimes. Contents were identical except where a zip holds another zip (the install zip holds
the update zip) and its SHA256SUMS. scripts/release-normalize.py rewrites each archive right
after Kiln's tool writes it (Kiln's tools unchanged): zips sorted by name, every date the Kiln
commit's time (SOURCE_DATE_EPOCH if set), no extra fields, same bytes and modes, deflate at
level 9; the .swu keeps its order (sw-description first), mtimes the same time, inodes 1, 2,
3... It checks every entry's CRC, size and mode before replacing a zip. ad5x-release-files.sh
normalizes the update zip and .swu before make_install_stick.sh copies the zip, then the
install and rescue zips; n4m-release-files.sh the Neptune install kit (INSTALL=1).

Check, scripts/release-repro-check.sh (release files twice, 2 s apart, byte compare;
release-diff.py lists any difference): **PASS**, install.zip 534ab4bc..., rescue.zip
443700da..., update.swu 3975d16e..., update.zip 19fb45e7..., SHA256SUMS 57ed88c6...; the
update zip's own SHA256SUMS checks, its squashfs == the deploy image, unzip -t clean, .swu
order sw-description, ad5x-slot-b.sh, rootfs.squashfs. ad5x-test.sh's recovery step now
normalizes its .swu as the release does: kiln-testbuild r12b, recovery step PASS, 166
passed / 0 failed, 318 s (folder cleaned to logs). The printer files in
work/ad5x-release-nss and work/n4m-release-nss were not rebuilt (kept for a retry; their
zips are from before the normalizer).

## Round 13: Kiln boot-health 2db0b616 (2026-12-16)

Branch trial-boot-health (not main): Kiln pinned to boot-health 2db0b616 (S99ad5x-booted's
floor check, printer-health); flashforge-x2600 writes /etc/kiln/health.conf (CONFIRM from the
device.toml, printer-stack), kiln-system installs /usr/libexec/kiln/printer-health. The
Neptune recipe was not updated for boot-health in this round (see the follow-up below).

GOOD: build 305 s, rc 0, smoke PASS (system and recovery), vendor-free CLEAN x3; system
9fcb511c, recovery 273b019a; S99ad5x-booted and printer-health byte-identical to Kiln's;
printer-health's imports load under qemu. work/ad5x-release-boot-health/
kiln-os-v1.3.0-yocto-trial-update.zip 95,064,694 B, sha256
3c65952902a46fcf03f346eafe165d328e4a8192d089f9a9a736da83339d057a. Tests (r13, 1590 s): all
eight steps PASS (test_mcu 103/0 with the early and mcu-state cases, test_recovery 166/0,
fb_show and boot_logo all passed).

Extra Kiln tests (r13x, ad5x-test.sh tool: steps): test_printer_health.py 35/0,
test_kernel_fallback.sh 529/0, test_watchdog.sh 114/0, test_mcu.sh 103/0, test_boot_logo.sh
and test_fb_show.sh all passed. test_klipper_host.sh not runnable on the Tower: its bwrap
--tmp-overlay can't mount in the test container (nested overlayfs, "Invalid argument"), and
Kiln's tests.list marks it laptop-only. test_install.sh (stock firmware copied read-only from
kiln-builder, removed after): make_install_stick.sh refused the images: Kiln's vendor-free
check with the stock reference finds /etc/e2scrub.conf (e2fsprogs) byte-identical to stock's,
in the system and the recovery. Not in Buildroot's images; fixed on main (f348dff, its own
uninstalled package); the GOOD and BROKEN files still carry it. The release script's check
had no stock reference, so it reported CLEAN.

BROKEN-TEST (branch TEST-ONLY-broken-nss, kas/TEST-ONLY-broken-nss.yml, own TMPDIRs, never
released): VERSION v1.3.0-yocto-BROKEN-TEST, nsswitch compat for passwd/group/shadow without
libnss_compat, kiln-rootfs-smoke skipped for the system image only (loud warning); the
carried recovery is the normal one (smoke PASS). Build 386 s (330 of 7263 tasks run) plus
96 s for zip-native and the release files (a fresh TMPDIR's sysroot has no zip-native).
rootfs-smoke on it: FAIL, 7 problems, exit 1 (root, klipper, www-data unknown). work/
ad5x-release-BROKEN-TEST/kiln-os-v1.3.0-yocto-BROKEN-TEST-update.zip 95,064,700 B, sha256
6f4586aaa819cc6fddcb38600390f2353210eafa97dc6df45447f964958f4323.

Review notes on boot-health: the floor reads port 22 once, without a wait (a dropbear not yet
listening at S99 would count as a failed start and reboot to slot A; a short retry would
remove the risk); a failed floor in "early" doesn't reboot (by design).

Printer test (AD5X, done by the coordinator): PASS. BROKEN-TEST failed the floor check twice,
rebooted itself and came up in the recovery with no hands on the printer. GOOD then confirmed
its first start through printer-health in about 47 s, and the next start of that known
release confirmed on the floor checks alone.

Follow-up (owner: "fix all"), before the next round on a newer boot-health commit:
- Neptune recipe (trial-boot-health): neptune4max-system no longer installs or chmods
  /usr/libexec/neptune/printer-health; kiln-system's /usr/libexec/kiln/printer-health is the
  helper (RDEPENDS kiln-system). As neptune4max-system.mk does, the recipe writes
  /etc/kiln/health.conf (CONFIRM from device.toml [boot] confirm, then the package's
  health.conf) and makes /etc/neptune/confirm-by-printer-stack only for printer-stack.
- rootfs-smoke, new "boot" section (main): every /usr/libexec path in the start scripts' code
  exists and is executable (the parser saw only setsid, or an assignment, for
  printer-health); with /etc/kiln/health.conf, CONFIRM is ssh or printer-stack, each *_CMD's
  program exists, the Neptune marker agrees with CONFIRM, and for printer-stack printer-health
  is there and its Python modules load under qemu. Checked on existing images without a
  build: AD5X GOOD PASS, BROKEN FAIL (the same 7 problems), the current Neptune image PASS;
  each fault made by hand fails (json module removed, printer-health not executable,
  CONFIRM=sometimes, the unfixed recipe's old path, no marker, no printer-health).

## Round 14: Kiln boot-health ab83a564 (2026-12-16)

Kiln ab83a564 (on 2db0b616): failed checks recorded on /data (userspace-failed, so extended
memory isn't blamed for them), the health log /data/ad5x/health/log, the floor's port-22 retry
(up to 10 s), FAIL_CMD in health.conf; the recovery's rc_uboot_fresh changes, so the recovery
ID changes. Branch trial-boot-health (pin, Neptune recipe from the follow-up above, main's
e2scrub fix); TEST-ONLY-broken-nss merged from it. One Tower job at a time, Tower idle for all.

| Job | Wall | Tasks (attempted/run/sstate) | Result |
|---|---|---|---|
| AD5X GOOD + release files | 346 s | 7263/129/274 | smoke PASS x2, vendor-free CLEAN x3 (recovery 240 files: e2scrub.conf gone) |
| AD5X BROKEN-TEST + release files | 339 s | 7312/24/827 | system smoke skipped (TEST ONLY); rootfs-smoke on it FAIL, 7 problems |
| Neptune + update squashfs | 273 s | 8162/67/299 | smoke PASS x2, vendor-free CLEAN |
| Neptune qemu-image-test | 874 s (test 807 s) | | 117 passed, 1 failed (display_connector without a screen, as Buildroot) |
| AD5X tests (kiln-testbuild r14) | 1486 s + 4 s | | 8/8 PASS (boot-smoke rerun: first launch without KILN_SMOKE_LIB) |
| Kiln tool tests (r14) | 1364 s | | 7/8 PASS; test_install.sh rerun 752 s PASS |

Outputs:
- GOOD: system b701e653 (95,064,064 B), recovery 810682ae (8,540,160 B), **recovery ID
  7d21837136cdb83a** (was 31bbd36d65875ab0). S99ad5x-booted, printer-health and the recovery's
  recovery.sh byte-identical to Kiln ab83a564. work/ad5x-release-bh14/
  kiln-os-v1.3.0-yocto-trial-update.zip 95,064,694 B, sha256
  49f388c22c2b3d4986ef1ae980141640c346cc4761c00ab98294c4448e76da5c.
- BROKEN-TEST: system 96f52d03, carried recovery 1a151ee9 (normal nsswitch, smoke PASS, the
  same recovery ID 7d21837136cdb83a). VERSION v1.3.0-yocto-BROKEN-TEST, nsswitch compat without
  libnss_compat, root/klipper/www-data unknown; S99ad5x-booted and printer-health == ab83a564.
  work/ad5x-release-BROKEN-TEST-bh14/kiln-os-v1.3.0-yocto-BROKEN-TEST-update.zip 95,064,700 B,
  sha256 20e64f3c48cd571f7506ed25bb42e7d5d6b2f9c969b0fb59dd2ed1c1f129bb19.
- Neptune: printer-health only at /usr/libexec/kiln (== Kiln), /etc/kiln/health.conf
  CONFIRM=printer-stack, confirm-by-printer-stack present. work/n4m-release-bh14/
  kiln-os-v1.3.0-yocto-trial-neptune4max-update.squashfs 68,198,400 B, sha256
  0bd3fec0cd1788b6900a590d6aaedcf36cccac169b8a59e21ee66ab51ba468fb. qemu-image-test's
  boot-health checks now run (it looks for /usr/libexec/kiln/printer-health): "printer stack
  confirmed the update (S98printer-health)", "printer-health rebooted, next boot: back to
  slot b", "not counted as a failed boot" all PASS.

Kiln tool tests (ad5x-test.sh tool: steps, Kiln ab83a564): test_mcu.sh 103/0,
test_boot_logo.sh and test_fb_show.sh all passed, test_recovery.sh 101/0 (the recovery step's
own run of it is in the 8/8), test_recovery_memrecord.sh 13/0, test_kernel_fallback.sh 550/0,
test_printer_health.py 37/0, test_install.sh all passed (part A 41/0 x2, part B 90/0, part C
no zMod 55/0; make_install_stick refuses an image with stock drivers). test_install now gets
past the vendor-free check (e2scrub fix); its first run stopped at line 601 for want of a host
mksquashfs in the test copy: ad5x-test.sh links mksquashfs as well as unsquashfs now (main),
and defaults KILN_SMOKE_LIB/BITBAKE_LIB to the round's smoke-lib/ and bitbake-lib/.
test_klipper_host.sh not run (laptop-only, see round 13). r14 folder cleaned to its logs; the
stock firmware copy deleted.

Printer test of round 14 (AD5X, done by the coordinator): passed in full. The new recovery
(ID 7d21837136cdb83a) was written and boot-tested; BROKEN-TEST went to the recovery by itself;
the memory wasn't blamed for its failed checks; the health log (/data/ad5x/health/log) and
the fallback history were correct.

## Round 15: Kiln boot-health ac6a49d7, content ID (2026-12-16)

Kiln ac6a49d7: /etc/kiln-content-id (board/common/content_id.py at the end of post-build.sh:
sha256 over every file's path, mode and content and every link's target, without
/etc/ad5x-release; 16 hex digits); S99ad5x-booted keys confirmed-release on the release line
plus that ID. No BROKEN image this round.

Yocto side (main):
- kiln-image: content_id.py again as the last image preprocess command (kiln_content_id,
  :append), over the final tree: after kiln_pyc_paths, a printer's own post-build, OE's rootfs
  steps, kiln_var_layout, kiln_passwd; after it only reproducible_final_image_task (file times).
  A parse-time check fails the build if anything else runs after it. The post-build's ID was
  not the final one: AD5X 1fe21dbe50575fce -> 8317b4251430eef6, Neptune 526988a6b9c42a3c ->
  71a098cb594c91b5.
- rootfs-smoke: /etc/kiln-content-id required when a start script reads it; 16 hex digits;
  equal to its own recompute (written separately from Kiln's script; both gave 8317b4251430eef6).
  The smoke task now runs under pseudo, as do_image (pseudo keeps owner read/write on disk:
  outside it, sudo 4111 and busybox.suid 4755 show other modes); qemu -U LD_PRELOAD keeps
  libpseudo away from the target's programs (first build: 2 false problems, fixed).
- OE's /etc/timestamp and /etc/version removed from every Kiln image (kiln-skel): they hold the
  Kiln commit's date, so the recovery ID changed with every Kiln commit (ac6a49d7 alone gave
  4c60b81772d5b019 instead of 7d21837136cdb83a, the recovery otherwise identical). Not in
  Buildroot's images; nothing in Kiln reads them. The recovery ID changes once, to
  **c9f0ae1975b3888b**, and then follows only the recovery's content: the round 14 and round 15
  recovery trees, both without the two files, give the same ID (051ac7c74a5c01fe unpacked as a
  user, which drops busybox.suid's setuid bit; c9f0ae1975b3888b in the build, under pseudo).

| Job | Wall | Tasks | Result |
|---|---|---|---|
| AD5X GOOD (first try) | 231 s | 7258/56/278 | smoke FAIL: 2 false problems from LD_PRELOAD under pseudo (fixed) |
| AD5X GOOD + release files | 251 s | 7263/23/275 | smoke PASS x2 (content ID matches), vendor-free CLEAN x3 (recovery 238 files) |
| Neptune + update squashfs | 243 s | 8162/29/298 | smoke PASS x2 (content ID matches), vendor-free CLEAN |
| Neptune qemu-image-test | 862 s (test 802 s) | | 117/1 (display_connector without a screen); boot-health checks PASS |
| AD5X tests (kiln-testbuild r15) | 1547 s | | 8/8 PASS; boot-smoke: content ID 8317b4251430eef6 matches |
| Kiln tool tests (r15) | 1437 s | | 8/8 PASS: mcu 103/0, boot_logo, fb_show, recovery 101/0, install (A 41/0 x2, B 90/0, C 55/0), kernel_fallback 558/0, printer_health 45/0, recovery_memrecord 13/0 |

Outputs: system 6b2e5b1e, recovery aa1e6a90 (ID c9f0ae1975b3888b). work/ad5x-release-bh15/
kiln-os-v1.3.0-yocto-trial-update.zip 95,064,694 B, sha256
b6fc85023a53618ab23c32f2e63b4550594430a2fd84aa95ad8722905c6254b9; content ID 8317b4251430eef6.
work/n4m-release-bh15/kiln-os-v1.3.0-yocto-trial-neptune4max-update.squashfs 68,198,400 B,
sha256 59a8d336b20a8ed1666ff924e5d0ad5855252c830b2d861360a8230df25aa366; content ID
71a098cb594c91b5.

Same release line, other content, other ID (both unpacked the same way, rootfs_smoke's
recompute): round 14 GOOD 729ab2443f61ca22, round 15 GOOD dc9031c443df1db1, both "Kiln OS
v1.3.0-yocto-trial (2026-12-16)", 8 files differ; round 15 with one byte added to
/etc/kiln/health.conf c60cccf434fb51dc, restored dc9031c443df1db1.

Note on Kiln (Buildroot): content_id.py runs at the end of board/common/post-build.sh, before
a printer's own post-build script (the Neptune's board/neptune4max/post-build.sh) and
Buildroot's later steps, so there the ID doesn't cover those (its docstring says so).

Printer tests of round 15 (done by the coordinator): all 4 passed. Owner decision after it:
the first Yocto-built release candidate is v1.3.0-rc5, for the AD5X and the Neptune 4 Max (the
printers of rc4); the Creator 5 stays out.

## Round 16: licences and sources from OE's archiver (branch legal-info)

kas/legal-info.yml (archiver, ARCHIVER_MODE[src] original, target recipes, every licence but
CLOSED/Proprietary) + classes/kiln-legal.bbclass (per recipe: Buildroot's legal-info columns
and the patch check, kiln-legal.json next to the archive) + scripts/legal-info.py (Buildroot's
layout: kiln-os-TAG-licenses.tar.gz with README.txt and main/, recovery/, neptune4max/, each
manifest.csv, licenses/, yocto-build.txt, legal-info.sha256; sources/src-*-yocto.tar plus
Fluidd/Mainsail tag sources, upstream Klipper at build_mcu.sh's revision for the boards'
firmware, the build layers). Fails when a GPL/LGPL recipe of an image lacks its source or a
patch. At Kiln ac6a49d7: update.zip and the Neptune update file byte-identical to round 15
with the archiver on (images unchanged). First build with it: AD5X 251 -> 329 s (+78 s),
Neptune 243 -> 292 s (+49 s); archiver task time (CPU, summed) AD5X main 282 s, recovery 60 s,
Neptune main 143 s, recovery 6 s; sstate keeps it afterwards. legal-info.py 16-22 s.
deploy/sources 2.74 GB (main TMPDIR) + 0.88 + 1.26 GB (recoveries). One copyleft recipe
without source: u-boot-kiln-neptune4max (GPL-2.0-or-later & Proprietary, rkbin), not in
the update file; matters only if the Neptune's install files ship.

## v1.3.0-rc5: the first Yocto-built release candidate (branch rc5)

Kiln 170cf141 (master: boot-health + slot-A writer flock + CHANGELOG "Built with Yocto" +
check_vendor_free.sh's Buildroot interfaces line). kas/release-rc5.yml: KILN_VERSION
v1.3.0-rc5 + the archiver. scripts/rc-release.sh: Kiln's tools/release.sh v1.3.0-rc5
--public --no-build --neptune4max --dry-run --pre, unchanged, in a clean checkout, on a
Buildroot-shaped folder of links to the Yocto images (stock firmware for the vendor-free
hash check; buildroot/output/host/bin/unsquashfs gives unpacked files owner read, as root
would see them), then legal-info.py, SHA256SUMS + licences line, sources/SHA256SUMS,
manifest.txt (github=kilnos-labs/kiln-os, branch=master, neptune4max_install=no).

Found on the way: DISTRO_VERSION "1.3-yocto-trial" in os-release and /etc/issue.net (now 6.0,
the Yocto release, as Buildroot put its own there; issue.net removed: not in Buildroot's
images); the Neptune images carried /etc/e2scrub.conf (stock's bytes; now its own package,
as on the AD5X); Kiln's vendor-free check flagged Buildroot's lo-only /etc/network/interfaces
in the recovery the Neptune update file carries since Kiln 1f903c44 (fixed on Kiln's side,
170cf141). Recovery ID c9f0ae1975b3888b -> c4e995ffc50cb4b4 (os-release, issue.net).

| | |
|---|---|
| AD5X main | content ID 9a5a72e6fba96a7f, squashfs 95,064,064 B a051a1f9 |
| AD5X recovery | ID c4e995ffc50cb4b4, squashfs 8,540,160 B ace2c1fe |
| Neptune system | content ID 99aa6f2e7f12a7ac, 68,198,400 B ebfa60ac |
| update.zip | 95,064,894 B 21fb7848ac07bd56da204edc55e76401f3a4210d964a5f3f3b1fcbad7264e6d7 |
| update.swu | 95,072,768 B 8623d8ecaa7f5c4b676933041e8188c8bc1eca7acb407297b4b9f1cfc8d22f59 |
| install.zip | 105,567,519 B 3b597061801b3de3d447814f2e3d260072e1552f3b66025cb94cee71f0d229c7 |
| rescue.zip | 307,491 B 464471fb23c16355ad921eb15ee7b942e6966dfbf5d315e4ca5ae13789587b24 |
| neptune4max-update.squashfs | 68,198,400 B ebfa60acba3bf5b77d057cb08c4cdb7c4673a73866aeca3a14a3a04ddd1c0aca |
| licenses.tar.gz | 1,968,853 B 66a4dc6e5dd77df42989e7447051f86c52abcf1cbfa4aa39c5314fd3eca01888 |
| sources/ | 135 archives, 2,236,925,333 B (with src-kiln-yocto-d692d6b62d10-yocto.tar.gz, 230,430 B) |
| vendor-free | main 5930 files, recovery 237, install stick 6171: CLEAN with the stock hashes |
| licences | PASS: every GPL/LGPL recipe of main (91), recovery (33), neptune4max (105) with source and patches |
| AD5X tests | 8/8 PASS, 1569 s |
| Kiln tool tests | 8/8 PASS, 1443 s: mcu 103/0, recovery 101/0, install 41/0 x2 + 90/0 + 55/0, kernel_fallback 565/0 (flock cases), printer_health 45/0, memrecord 13/0, boot_logo, fb_show |
| Neptune qemu-image-test | 117/1 (the known display_connector check), 864 s |
| staged files | carry the built and tested images (rootfs in update.zip, recovery in install.zip) |
| stage | <build root>/staged/v1.3.0-rc5, copied to kiln-builder's staged/v1.3.0-rc5, sha256sum -c OK there; publish_staged's checks (simulated) PASS |

kiln-yocto: GPL-3.0 (owner, LICENSE = Kiln OS's text), README; its source archive (git
archive, .gitattributes export-ignore) leaves out this file, BUILD-TIMES.md, the survey
notes, the build machine's helpers and the trial kas variants. Scan before archiving: no
private addresses, keys, tokens, private emails or vendor files.

## v1.3.0-rc6 base-system bumps (branch rc6-bumps, 2026-12-16)

On rc5 (merged in). One commit per bump: OpenSSL 3.6.2 version recipe -> Wrynose's own
openssl 3.5.9 (3.5 LTS; the 3.6 line is out of support and 3.6.2 misses CVE-2026-45447 and
CVE-2026-84782, both High; `PE:pn-openssl = "1"` because 3.5.9 < 3.6.2 tripped insane's
version-going-backwards against the old pkgdata), nginx 1.30.2 -> 1.30.9 (the 28 backport
patches dropped, all in 1.30.9), dropbear 2026.91 -> 2026.95, mbedTLS 3.6.7 -> 3.6.8 (AD5X
recovery), ustreamer 6.52 -> 6.67, Neptune kernel 7.3.4 -> 7.3.9 (no Kiln 7.3 patches),
display-connector beff19fb, Fluidd 1.38.2 + Klipper 9ef7a5b0 (Kiln rc6-apps), HelixScreen
v1.2.0-alpha.12 (Kiln rc6-helix: .hxtr language packs), release file names (Kiln
release-names) + kas/release-rc6.yml (Kiln commit still a placeholder). Skipped: LVGL 9.6.1
(recovery UI renders differently: 65/65 screenshots differ, disabled buttons not greyed) and
Neptune U-Boot 2026.10 (Kiln 0001 applies only with fuzz; no rk3328 hardware test).

Found on the way: HelixScreen's Kiln patches (applied outside do_patch, as Buildroot does)
were not in its source archive (rc5 too: "0 patches"); kiln-legal.bbclass's
KILN_LEGAL_EXTRA_PATCHES puts them there with series.kiln (130 patches). Layer heads
re-checked 2026-12-16: no new wrynose commits (openssl 3.5.10 and python3 3.14.11 are in
stable/wrynose-nut only).

Built at Kiln 170cf141 without a release overlay, with test overlays (not committed): Klipper
and display-connector at their rc5 commits (Kiln 170cf141's patches) and, for HelixScreen,
the Kiln rc6-helix tree (8f1d0aad). The Klipper source archive is then labelled 0.14.0+git17
though it holds the rc5 commit: the integration build with Kiln rc6 is the real test of the
pins.

| | rc5 | rc6-bumps |
|---|---|---|
| AD5X main squashfs | 95,064,064 B | 95,047,680 B (bumps only), 95,932,416 B with HelixScreen alpha.12 (7cf01e29); slot 104,857,600 B: 8,925,184 B left |
| helix-screen (MIPS) | 29,482,256 B | 31,256,748 B; /usr/lib/helixscreen 40,611,753 B; translations _keys.hxtr ru.hxtr |
| AD5X recovery | 8,540,160 B | 8,544,256 B (3e794ef1), ID c60d8833f52e92c2 |
| Neptune system | 68,198,400 B | 68,210,688 B (195b2b27) |
| versions in the images | | OpenSSL 3.5.9, nginx/1.30.9, Dropbear 2026.95, ustreamer 6.67, mbedTLS 3.6.8 libs (recovery); MIPS32r5 / FP64 / nan2008 (readelf -A) |
| AD5X tests | 8/8, 1569 s | 8/8, 1602 s (bumps), 1418 s (with alpha.12) |
| Kiln tool tests | 8/8, 1443 s | 8/8, 1411 s (with alpha.12; mcu, boot_logo, fb_show, recovery, install, kernel_fallback, printer_health, recovery_memrecord) |
| web/SSH smoke (scripts/web-ssh-smoke.sh) | | AD5X 11/11, Neptune 11/11 (Kiln's test_webui_nginx.sh 25/0 with each image's nginx) |
| Neptune qemu-image-test | 117/1, 864 s | 117/1 (the same display_connector check), 792 s |
| licences (legal-info.py) | PASS | PASS, 130 archives; helixscreen 130 patches |
| vendor-free | CLEAN | CLEAN: main 6043 files, recovery 237 (names and types: no stock tree in the stage) |

## v1.3.0-rc6: the integration build (Kiln rc6 5effd625, 2026-12-17)

Kiln rc6 = master + release-names, rc6-apps, rc6-neptune, rc6-helix, rc6-kernel-ad5x, the
CHANGELOG security entry and plugin-list pins. kas/release-rc6.yml (KILN_VERSION v1.3.0-rc6
+ the archiver), no test overlays. The AD5X 6.6 kernel moves to 6.6.164-rt86 (kilnos-labs/
ingenic-sdk-6.6 3a6ee6b5; this recipe's vDSO patch 0001 dropped: in 6.6.164).

First pass (-k): 2 + 2 failures, both from the rc6-bumps test rounds in this build tree:
HelixScreen's patch step ran again on a tree an earlier patch set had patched (recipe fix:
the patch files in do_unpack's file-checksums), and klipper / neptune4max-mcu-firmware
version-going-backwards against the pkgdata of a test overlay that built the rc5 Klipper
commit under the new PV (cleansstate of those recipes before the rebuild; no recipe change).
One rebuild (owner's go): all clean.

| | |
|---|---|
| AD5X main | squashfs 96,010,240 B f50f6d37; content ID c063b724a10cb7c6; slot 104,857,600 B: 8,847,360 B left |
| AD5X recovery | 8,544,256 B 1efdec39, ID c60d8833f52e92c2 |
| AD5X kernel 6.6 | 6.6.164-rt86-ad5x, xImage 5,939,264 B (8 MiB limit) |
| helix-screen | 31,256,348 B; translations _keys.hxtr ru.hxtr |
| Neptune system | 68,288,512 B 115af5c3; content ID abeeac1e1a154c77 |
| flashforge-ad5x-update.zip | 96,011,070 B 7ebe8fd8506b5d51bb1992a9a27a3c21b9aea2df6693330651e8c77a37ccd37e |
| flashforge-ad5x-update.swu | 96,018,944 B e750318966cd344ab6f29c4007c4cc3751b7ad39bd4069a8eead112c7dcc964d |
| flashforge-ad5x-install.zip | 106,517,791 B 2c1b57872391823dfae0fc8e4b7f825230c195050ecaff3e7e1f18d9a07cdfbf |
| flashforge-ad5x-rescue.zip | 308,198 B d684c69ad7c2c8da30a611d67418465f137c327041e3d361e56cc3a385d618ed |
| elegoo-neptune4max-update.squashfs | 68,288,512 B 115af5c38f41498675b90d6b2d4bfa2ba9e1f7b6a074c95aa5c9f9d773be861b |
| old-name copies | update.zip, update.swu, neptune4max-update.squashfs: byte-identical to the new names |
| licenses.tar.gz | 1,968,911 B cfc61b2888db9a66d8f3157ad7087c444282a2e8ce0f061e6f322ac2fc1040f5 |
| sources/ | 135 archives, 2,246,405,817 B; linux-kiln-x2600 6.6.164 with 16 patches, helixscreen with 130 |
| licences | legal-info PASS (0 copyleft recipes without full source) |
| vendor-free (stock reference, 8077 files) | CLEAN: main 6040, recovery 237, Neptune system 6099 (in release.sh and on its own), rescue.zip 12 |
| AD5X tests | 8/8 PASS, 1401 s |
| Kiln tool + release tests | 11/11 PASS, 1405 s: mcu, boot_logo, fb_show, recovery, install, kernel_fallback, printer_health, recovery_memrecord, release_process, kiln_names, stage_publish |
| web/SSH smoke | AD5X 11/11, Neptune 11/11 |
| Neptune qemu-image-test | 117/1 (the known display_connector check), 781 s; its vendor-free step CLEAN |
| reproducibility | empty TMPDIRs (kas/repro.yml), 6.6.164 kernel compiled again (-C compile): xImage, main and recovery squashfs byte-identical |
| staged files | carry the built and tested images (rc6-staged-check PASS) |
| stage | <build root>/staged/v1.3.0-rc6, copied to kiln-builder's staged/v1.3.0-rc6, sha256sum -c OK (9 files, sources 135); publish_staged simulation PASS with REF=rc6 |

## Part C: Creator 5, round 1 (Kiln c5-rc6 fa77867f, 2026-12-17)

Machine `creator5` (meta-kiln-x2600) and layer `meta-creator5` (commit 0a69fee), built with
kas/creator5.yml:kas/trial-creator5.yml (Kiln branch c5-rc6 = rc6 + PR #123, archiver on).
One round with `bitbake -k kiln-image-creator5 mc:creator5-recovery:kiln-image-creator5-recovery
creator5-mcu-firmware`: 804 s, 795 of 8261 tasks run, 4 failed (runs.log shows rc=0: the
wrapper script's exit, bitbake's was 1). No image was made; nothing was fixed after the round.

AD5X and Neptune unchanged: `bitbake -S lockedsigs` of kiln-image-ad5x + the AD5X recovery and
boot loader (9544 task hashes) and of kiln-neptune4max-emmc (10419), at rc6-bumps 24bdbd6 and
with this branch: identical once sorted (the files differ in the order of equal lines only).

| Failure | Cause | Proposed fix | AD5X/N4M signatures |
|---|---|---|---|
| helixscreen do_compile (`cp: cannot stat .git/objects/...`, 239 lines) | `git commit` in do_kiln_helix_git_init starts git's detached auto-gc; it packed the top tree's loose objects (pack written 06:51:30) while do_compile (06:51:16) copied `${S}` | `git -c gc.auto=0 -c maintenance.auto=false commit ...` (or `gc.autoDetach=false`) in do_kiln_helix_git_init | AD5X helixscreen re-runs from git_init on; same image expected (.git is not shipped) |
| kiln-firmware-rtl815x do_create_spdx (main and mc:creator5-recovery) | NO_GENERIC_LICENSE given as an absolute path; SPDX 3 joins it onto `${S}` | `NO_GENERIC_LICENSE[...] = "LICENCE.rtlwifi_firmware-${KILN_FW_COMMIT}.txt"` and `file://LICENCE...` in LIC_FILES_CHKSUM, both relative to S (= UNPACKDIR) | none (Creator 5 only) |
| creator5-mcu-firmware do_package (buildhistory_list_pkg_files: no packages-split/*) | `PACKAGES = ""` with buildhistory | `inherit nopackages` instead of `PACKAGES = ""` (deploy-only recipe) | none |

Blocked by these: kiln-image-creator5 (waits for helixscreen and the firmware) and the recovery's
image step after do_image_qa (the firmware's SPDX). Built and checked by hand:

| | |
|---|---|
| Creator 5 kernel 6.6 | 6.6.164-rt86-c5, xImage 6,103,104 B (8 MiB limit), DT x2600/creator5-mcu.dts |
| recovery rootfs (do_rootfs PASS, tree 25,373,541 B) | kernel66 + S00ad5x-recovery-kernel, kernel.conf CHAINLOAD_CMDLINE='fbcon=rotate:3' STOCK_RUNS_RECOVERY=false, hwrevision "creator5 1.0", recovery ID e73cfff1035ea8f7, 7 rtl_nic files |
| boards' firmware (deployed, do_package failed after) | v0.13.0-822-g37d3df6ef; heaterboard.hex 508f2884, eboard.hex 2a5477c6, levelboard.hex 1af2f756, mainboard.bin f1960c95: same as build_mcu.sh on the laptop |

HelixScreen patches: Yocto's do_kiln_helix_patch runs `patch` with its default fuzz (2), and
Buildroot's apply-patches.sh with `-F0`. Kiln's 0131-creator5-fbdev-page-flip.patch hunk 5
applied here with fuzz 2 (after alpha.12's `apply_render_scale();`) where Buildroot refuses it.
Proposed: add `-F0` to do_kiln_helix_patch (Buildroot's flags; AD5X helixscreen signature
changes, its patches apply at fuzz 0 in Buildroot); the fixed 0131 comes from Kiln.

### Part C, round 2 (owner's go; the last round of this step): Kiln c5-rc6 d8e0c805

Commit 397357e: the three fixes above, `patch -F0` in do_kiln_helix_patch, Kiln c5-rc6 d8e0c805
(creator5 HelixScreen 0131/0132 refreshed for alpha.12). Fuzz 0 first checked without a
build: each series applied with Buildroot's flags to the archiver's unpatched alpha.12 source
(do_ar_original): AD5X (shared + ad5x, rc6 5effd625) 130/130, Neptune (shared) 78/78,
Creator 5 (shared + creator5, d8e0c805) 89/89, no .rej.

AD5X/Neptune task hashes against rc6-bumps 24bdbd6 (`bitbake -S lockedsigs`, sorted): Neptune
10419 unchanged (the Neptune image has no HelixScreen). AD5X: 29 tasks change, all from the
helixscreen recipe change (gc settings in do_kiln_helix_git_init, -F0 in do_kiln_helix_patch):
helixscreen do_kiln_helix_git_init, do_patch, do_kiln_helix_patch, do_configure, do_compile,
do_install, do_populate_sysroot, do_package, do_packagedata, do_package_qa,
do_package_write_ipk, do_populate_lic, do_deploy_source_date_epoch, do_create_spdx,
do_create_package_spdx (15), and the kiln-image-ad5x tasks after them (14: do_rootfs,
do_flush_pseudodb, do_kiln_rootfs_smoke, do_image, do_image_qa, do_image_squashfs_lzo,
do_image_tar, do_image_complete, do_populate_lic_deploy, do_create_rootfs_spdx,
do_create_image_spdx, do_create_image_sbom_spdx, do_create_package_spdx, do_build). AD5X
recovery and boot loader unchanged. Same patched tree expected (the AD5X series applied
without fuzz before), not built here.

Round 2 (`bitbake -k`, the three targets): **all 8305 tasks succeeded**, 1007 s (72 run,
8233 from sstate/current).

| | |
|---|---|
| main squashfs-lzo | 96,387,072 B 2452d999; slot 104,857,600 B: 8,470,528 B left; content ID 2fd09509c801af0c |
| main ext4 | 805,306,368 B (768 MiB) 244b6dc1, label CREATOR5ROOT |
| recovery squashfs | 14,438,400 B 8327aa9d, ID d0a47f721fdb9562 (the copy in the main image the same), hwrevision "creator5 1.0", 6.6 source-id ba0f4c2fdca6ad67 |
| kernel 6.6 | 6.6.164-rt86-c5, xImage 6,103,104 B (8 MiB limit), creator5-mcu.dts; chainload.ko 10,900 B; in main and recovery |
| boards' firmware | v0.13.0-822-g37d3df6ef, heater 508f2884, eboard 2a5477c6, level 1af2f756, mainboard.bin f1960c95 (= laptop build_mcu.sh); stage A, no SimpleFOC |
| rootfs smoke | main PASS (44 start scripts, 134 programs, 71 binaries), recovery PASS (19, 72, 28) |
| device files | device.json creator5 / flashforge-creator5; chainload.conf fbcon=rotate:3, STOCK_RUNS_MAIN=false; recovery kernel.conf STOCK_RUNS_RECOVERY=false; health CONFIRM=ssh; 7 rtl_nic files in both; no ad5x-system, no 7.3; return-stock/restore-stock/bootloader-install = Kiln's ad5x-only refusal; SPL table userdata 11935744 |
| Klipper | creator5: 9 configs, defaults printer.cfg unit.cfg, 15 creator5_* extras; 209/209 .py compile with the image's python3 (qemu-mipsel -cpu P5600) |
| HelixScreen | Creator 5 / 5 Pro pictures, no unit images, 89 patches |
| ABI (readelf -A) | helix-screen, python3, kiln-host, nginx, swupdate, ad5x-recovery-ui: MIPS32r5, FP64, nan2008 |
| vendor-free (rc6-stock, 8077 files) | CLEAN: main + recovery, 6205 files |
| licences | legal-info PASS (0 copyleft recipes without full source), 104 archives 1,036,202,599 B, licenses.tar.gz 1,068,237 B |
| web/SSH smoke | 11/11 (Kiln's test_webui_nginx.sh 25/0 with the image's nginx), in a throwaway container of kiln-builder:rc4 (bwrap) |

Not done: Kiln's Creator 5 tool tests on these images, a release kas file, reproducibility,
Buildroot-vs-Yocto file compare, any printer test.

## Main line: Creator 5 in, every printer on Kiln master 4179c8c0 (2026-12-17)

Branch rc6-bumps (kas/release-rc6.yml's branch; main is still rc5): creator5 merged
(fast-forward), commit 9c6c3ac. kas/common.yml pins Kiln master 4179c8c0 (rc6 5effd625 + 3
CHANGELOG commits; the Creator 5 parts of PR #123's first 39 commits, creator5 HelixScreen
0122-0129, no 0130-0132). kas/master-check.yml = kas/release-rc6.yml with Kiln master, for the
compare with the published rc6 files. Kiln mirror: refs/heads/master added (kas needs the
branch; the commit was there). HelixScreen at fuzz 0 on master's tree (dry run): AD5X 130/130,
Neptune 78/78, Creator 5 86/86.

Round 1 (one round, `bitbake -k` per printer):

| | result | wall |
|---|---|---|
| AD5X (main, recovery, boot loader) | **1 failed**: helixscreen do_kiln_helix_git_init ("git init in lib/lvgl failed"): no main image | 155 s |
| Neptune 4 Max (kiln-neptune4max-emmc) | all 9336 succeeded | 247 s |
| Creator 5 (3 targets) | all 8305 succeeded | 820 s |

AD5X failure: do_kiln_helix_git_init is not repeatable on a tree it already ran on. Its
signature changed (gc settings, 397357e) but do_unpack's did not (the AD5X patch set is the
same), so it ran again on rc6's unpacked, git-initialised and patched tree: lib/lvgl/.git is a
directory there (the step only removes the top .git and the submodule .git files), `git commit`
finds nothing to commit and exits 1. The Creator 5 unpacked again (its patch set changed), so
round 2 and this round passed. Proposed fix: `do_unpack[vardeps] += "do_kiln_helix_git_init
do_kiln_helix_patch"` in helixscreen_git.bb (a changed git-init or patch step unpacks a fresh
tree first, as the patch files already do); AD5X helixscreen from do_unpack on re-runs.

Compare with the published rc6 files (rc6 = Kiln 5effd625; master's only change is CHANGELOG.md):
no image from master can be byte-identical: every rootfs file time is the Kiln commit date
(REPRODUCIBLE_TIMESTAMP_ROOTFS = KILN_DATE_EPOCH): 5effd625 04:43:13 UTC, 4179c8c0 09:50:38 UTC.

| | rc6 | master | what differs |
|---|---|---|---|
| AD5X main | 96,010,240 B f50f6d37 | not built (failure above) | HelixScreen binary not comparable this round |
| AD5X recovery | 8,544,256 B 1efdec39, ID c60d8833f52e92c2 | 8,544,256 B e011d93f, ID c60d8833f52e92c2 | all 635 files identical in content, mode, owner, size; only the file times (commit date) |
| Neptune system | 68,288,512 B 115af5c3, content ID abeeac1e1a154c77 | 68,288,512 B 81c696cf, content ID 8b641cbd301f1225 | 6734 files: 5 differ, all from the Kiln commit: /etc/kiln-version (COMMIT=), /etc/kiln-content-id (over kiln-version), recovery/neptune-release (SOURCE_DATE=), recovery/uInitrd (915 files, only etc/neptune-release differs, plus header time/CRC; 52 B smaller), recovery/SHA256SUMS; plus every file time |

Tests (the AD5X set needs the main image: not run):

| | |
|---|---|
| Neptune | rootfs smoke PASS (main 41 start scripts, recovery 14); qemu-image-test 117/1 (the known display_connector check, as rc6), 788 s; vendor-free CLEAN (6099 files) |
| Creator 5 | smoke PASS both; squashfs 96,317,440 B (8,540,160 B left), recovery 14,438,400 B ID d0a47f721fdb9562 (= round 2), ext4 768 MiB CREATOR5ROOT; 6.6.164-rt86-c5 6,103,104 B; content ID 254152bc3c775374; vendor-free CLEAN (6203); legal-info PASS (helixscreen 86 patches); Klipper 208/208 .py; ABI MIPS32r5/FP64/nan2008 |

### Main line rebuild (owner's go): helixscreen fix 4e758b6

Fix: `do_unpack[vardeps] += "do_kiln_helix_git_init do_kiln_helix_patch"` and each
git-init folder's own .git removed first. Task hashes against 397357e (`bitbake -S
lockedsigs`, kas/release-rc6.yml): Neptune 10419 unchanged (no rebuild); AD5X: helixscreen
from do_unpack on (19 tasks, with do_ar_original, do_kiln_legal, do_deploy_archives) and the
14 kiln-image-ad5x tasks; AD5X recovery and boot loader unchanged. The recipe is the Creator
5's too: rebuilt.

Note: a `bitbake -S` dump with another kas file (kas/release-rc6.yml, Kiln 5effd625) removes
the deploy files of the master builds as stale sstate outputs (the Neptune system image of
round 1 went at 11:00; its copy in work/m1-ncmp, 81c696cf, was used for the tests).

| | result | wall |
|---|---|---|
| AD5X (main, recovery, boot loader) | all 8404 succeeded; smoke PASS (main 42 start scripts, recovery 20) | 736 s |
| Creator 5 | all 8305 succeeded; smoke PASS | 762 s |

AD5X against the published rc6 files:

| | rc6 | master | |
|---|---|---|---|
| main squashfs | 96,010,240 B f50f6d37, content ID c063b724a10cb7c6 | 96,014,336 B 9e5405ff, content ID 041388b3ab1efaa0; slot: 8,843,264 B left | 6942 files, none added or removed; mode/owner/size the same but helix-screen's; 5 contents differ (below); every file time = commit date |
| recovery | 8,544,256 B 1efdec39, ID c60d8833f52e92c2 | 8,544,256 B e011d93f, ID c60d8833f52e92c2 | 635 files identical in content, mode, owner, size; only file times |
| kernel 6.6 | 6.6.164-rt86-ad5x, 5,939,264 B | the same, byte-identical | |

Main squashfs, the 5 files: /etc/kiln-version (COMMIT=), /etc/kiln-content-id (over it),
/usr/share/ad5x/recovery/rootfs.squashfs and rootfs.sha256 (the recovery above: file times
only), and **/usr/lib/helixscreen/bin/helix-screen: not byte-identical** (rc6 31,256,348 B
0f474157, master 31,256,956 B 3cabbd76). Same 1379 dynamic symbols, same NEEDED, same 43,065
strings; code layout differs (.text -0x5a0, .got +0x260, .MIPS.stubs -0x180, .rodata +0x60,
.eh_frame, build ID). Cause: HelixScreen's build is not reproducible from one build to the
next, not -F0 or the gc settings: the Creator 5's two builds of the same sources
(Kiln master, same patches; between them only this commit's vardeps and .git removal, which
change no source) differ too: sstate ef70 (round 1) 30,994,924 B 7a45514d, d459 (this
rebuild) 30,994,636 B c3054e92. The published rc6 binary is sstate b8d6 (rc6 build).
Not fixed (owner's call): find the non-deterministic step (LTO partitioning with
-flto=auto, or link order from the build tree).

AD5X tests: rootfs smoke PASS; vendor-free CLEAN (main + recovery, 6277 files); legal-info
PASS (AD5X main + recovery, 106 archives, licenses.tar.gz 1,087,298 B); web/SSH smoke AD5X
11/11, Neptune (81c696cf) 11/11. Kiln's AD5X tests 8/8 PASS (1555 s: boot-smoke, image,
moonraker, moonraker-py, wizard, mcu, recovery, root-password-images); tool tests 11/11 PASS
(test_install.sh's part B failed first with "bwrap: Can't create file /usr/prog/config:
Permission denied": the test copy of the stock firmware was uid 1000's, rc6's root's; again
with a root-owned copy, 761 s: part A 41+41, B 90, C 55 passed; the other ten in 811 s). Run
in a throwaway privileged container of the kiln-builder:rc4 image (as kiln-testbuild:
binfmt_misc mounted inside it, no network), not in kiln-testbuild.

### HelixScreen reproducible: Kiln master 461a9722, patch 0133 (owner's go)

Cause: the Makefile takes LVGL_SRCS (line 405) and THORVG_SRCS (line 453) from `find`,
whose order follows the file system; each fresh copy of the tree on ZFS lists them in
another order, so the link order and the binary change. Kiln 461a9722 adds
buildroot/patches/shared/helixscreen/0133-build-sources-in-sorted-order.patch: both lists
in `$(sort ...)`. Fuzz 0 on alpha.12: AD5X 131, Neptune 4 Max 79, Creator 5 87 patches, all
apply; `check_patch_order.py` and `--apply helixscreen` for the three printers pass.
kas/common.yml and kas/master-check.yml pin 461a9722 (5fbc0a0).

Check: `bitbake -c cleansstate helixscreen && bitbake helixscreen`, twice per printer
(scratch work/hrr.sh, work/cuorder.sh):

| | pass 1 | pass 2 | wall (job) |
|---|---|---|---|
| AD5X build-tree helix-screen | 705,304,608 B 8feac5d4 | the same | 1450 s (build 648 s + 652 s) |
| AD5X package helix-screen | 31,256,728 B 1f47f2b1 | the same | |
| Creator 5 build-tree helix-screen | 698,203,748 B 943cfd26 | the same | 1457 s (build 654 s + 655 s) |
| Creator 5 package helix-screen | 30,994,736 B 9a8b64e0 | the same | |

Compile-unit order (DWARF CUs of the unstripped binary, link order): 142 LVGL units, in
sorted order and the same in both passes, on both printers; no ThorVG unit is linked
into helix-screen. The `[CC]` start order in log.do_compile differs between passes
(make -j scheduling) and does not reach the binary. Before 0133 the Creator 5's two
builds of one source gave 7a45514d and c3054e92. The new AD5X helix-screen differs from
rc6's 0f474157 (one-time layout change, CHANGELOG Unreleased). No image built in this
step: the AD5X image's helix-screen hash and content ID at 461a9722 are not measured yet.

## Repository split, first batch: identical output (2026-12-22)

Branch split-batch1 (layers by level, no paths in signatures) against main
38ef4b6, Kiln e2843810 (v1.3.0), TMPDIRs of their own, shared sstate and hash
server. References: AD5X and Neptune the v1.3.0 build of 2026-12-20, Creator 5
built from main in the same round. All four jobs rc 0, no failed task.

| | result |
|---|---|
| Neptune 4 Max | identical: system squashfs 68,325,376 B 08a041e4, recovery bundle, boot and recovery FAT, eMMC image, kernel, MCU firmware, boot loader |
| Creator 5 | identical: main squashfs 96,690,176 B 33a68e47, recovery 14,442,496 B 81bc7a3a, xImage 9141491c, MCU firmware |
| AD5X | both xImages and the boot loader binaries identical; main and recovery squashfs differ by the build day only |

- AD5X: Kiln's board/common/recovery/post-build.sh writes the clock's date into
  the recovery's /etc/ad5x-release ("SOURCE_DATE_EPOCH= date"): 2026-12-20
  against 2026-12-22. The main image carries that recovery (rootfs.squashfs,
  rootfs.sha256) and its content ID covers it. With the old line back in the new
  trees both are equal to v1.3.0's (names, modes, owners, times, content), and
  Kiln's content_id.py gives v1.3.0's ID d0f9ce89f8e8e68e. The recovery's own ID
  leaves the line out: 6d86c29020d6c1a8 in both.
- Not in any release file: the boot loader's report.txt and u-boot-spl.map name
  the TMPDIR (debug strings one byte longer with its name); the test tars have
  the clock's time on the content ID files; the Creator 5's ext4 has a random
  UUID and hash seed (same 6896 entries).
- Package manifests: klipper, display-connector and neptune4max-mcu-firmware are
  neptune4max packages now, flashforge-x2600-recovery an ad5x one.
- BusyBox, klipper's c_helper.so, ustreamer, wpa_supplicant, SWUpdate, both MCU
  firmwares: not measured apart, but built again here with the same result
  (the Creator 5's firmware came from sstate).

## Success criteria (study section 7)

| # | Criterion | Status |
|---|---|---|
| 1 | Image passes the builder's QEMU check (boots, Klipper host up, Moonraker answers) | **pass**: Kiln's full qemu-image-test.sh 117/118 (the one failure, display_connector restart without a screen, fails the same on Buildroot), boot script 19/19, vendor-free clean |
| 2 | System squashfs within 10% of Buildroot's | **pass**: +3.4% at the same zstd level (68,038,656 vs 65,769,472 B, Buildroot without its stamp files); as built 68,145,152 vs 66,809,856 B |
| 3 | Cold build; no-change rebuild < 5 min; one changed Kiln script < 5 min | **pass**: cold (empty sstate, offline) 2812 s; no change 55 s; one Kiln script 247 s; one Python package 251 s |
| 4 | Second machine with Tower sstate + hashserv: < 20 min, >= 90% setscene | not run (read-only hashserv on :8687 up; sstate HTTP server not set up; no second machine used) |
| 5 | SPDX SBOM and license manifest | **pass**: image .spdx.json + license manifests by default; U-Boot's rkbin blobs as Proprietary (LICENSE_FLAGS rockchip-rkbin) in image_license.manifest; the rootfs SBOM does not list U-Boot (an eMMC-level SBOM would be its own step) |
| 6 | X2600 smoke test (pass / blockers) | **pass** (C/glibc/BusyBox); AD5X image: part B |
| 7 | Hours logged | session 2026-12-14 17:40 to 2026-12-15 01:25 (about 7.75 h wall clock, builds included) |

## Not done / remaining

Neptune 4 Max (milestone A) done except: criterion 4 (second machine), the Kiln-side
display_connector test failure, dropbear/OpenSSL older than Kiln's Buildroot (owner),
bit-reproducible Neptune system images (AD5X proven in round 10; Neptune FATs and eMMC image proven with 1ba48ea3), post-build files as recipes (owner: later), device.toml -> MACHINE
generator. Next: AD5X (part B), then Creator 5 (part C).

AD5X speed item (coordinator, for later): the 6.6 kernel is also built in the recovery
TMPDIR (mc:ad5x-recovery) though the recovery image does not use it.
