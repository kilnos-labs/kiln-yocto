#!/bin/bash
# One job of a release build, inside the kas container (scripts/release.sh
# starts it through scripts/tower-build.sh):
#   release-job.sh ad5x|neptune4max|neptune4max-test|stage|repro|ID VERSION COMMIT STAGEDIR
# ID: a printer of scripts/printers.sh.
# Everything it prints goes to /scratch/work/release-VERSION/JOB.log too.
# Exit 0 only when the job and all its checks passed.
set -uo pipefail
JOB=$1 V=$2 COMMIT=$3 STAGE=$4
T=/scratch/tmp/kiln TR=/scratch/tmp/kiln-ad5x-recovery
NS=$T/sysroots/x86_64/usr/bin
W=/scratch/work/release-$V
HERE=$(dirname "$(realpath "$0")")
mkdir -p "$W"
exec > >(tee "$W/$JOB.log") 2>&1
SQ=$T/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo
RQ=$TR/deploy/images/ad5x/ad5x-recovery/rootfs.squashfs
NQ=$T/deploy/images/neptune4max/neptune4max-out/neptune4max-system.squashfs
. "$HERE/printers.sh"
fail=0
ok() { echo "  ok   $*"; }
bad() { echo "  FAIL $*"; fail=1; }
X=$(mktemp -d "${TMPDIR:-/tmp}/release-job.XXXXXX")
trap 'chmod -R u+rwX "$X" 2>/dev/null; rm -rf "$X"' EXIT
build() {	# LOG TARGET...
	local l=$W/$1 t0; shift
	t0=$(date +%s)
	bitbake -k "$@" > "$l" 2>&1; local r=$?
	echo "  bitbake $* rc=$r $(( $(date +%s) - t0 ))s"
	grep -aE 'Tasks Summary|^ERROR|rootfs-smoke.*(PASS|FAIL)' "$l" | tail -20 | cut -c1-220 | sed 's/^/  /'
	sed -n '/^Build Configuration/,/^$/p' "$l" > "$W/$JOB-build-config.txt"
	[ $r = 0 ] || bad "bitbake $*"
	return $r
}
image() {	# NAME IMAGE (squashfs, ext4 or tar): its version and content
	rm -rf "$X/i"
	case $2 in
	*.ext4)	# debugfs says that it can't set the owners: not root here
		mkdir "$X/i"
		"$T/sysroots/x86_64/sbin/debugfs" -R "rdump / $X/i" "$2" > /dev/null 2>&1
		chmod -R u+rwX "$X/i" ;;
	*.tar) mkdir "$X/i"; tar -xf "$2" -C "$X/i" --exclude='./dev/*' 2> /dev/null ;;
	*) "$NS/unsquashfs" -q -d "$X/i" "$2" > /dev/null 2>&1 ;;
	esac
	[ -f "$X/i/etc/ad5x-release" ] || { bad "$1: can't unpack $2"; return; }
	if [ "$1" = recovery ]; then	# it has no kiln-version
		grep -qF " $V " "$X/i/etc/ad5x-release" && ok "$1 is $(cat "$X/i/etc/ad5x-release")" ||
			bad "$1: $(cat "$X/i/etc/ad5x-release"), not $V"
	else
	grep -qx "VERSION=$V" "$X/i/etc/kiln-version" && ok "$1 is $V, content ID $(cat "$X/i/etc/kiln-content-id" 2>/dev/null)" ||
		bad "$1: $(tr '\n' ' ' < "$X/i/etc/kiln-version"), not $V"
	fi
	! grep -rIqs -e yocto-trial -e 1.3-yocto "$X/i" || bad "$1 has trial strings"
	echo "  $1: $(stat -L -c %s "$2") bytes $(sha256sum < "$2" | cut -d' ' -f1)"
	chmod -R u+rwX "$X/i"
}
# keep_legal NAME TMPDIR: a build's own copy (links) of its source archives and
# licence texts, for rc-release.sh's legal-info. Two printers of one processor
# type share a folder, and a later build for one removes what only the other
# uses (the U1's libgpiod, gone after a Neptune job)
keep_legal() {
	local k=$W/legal/$1
	rm -rf "${k:?}"; mkdir -p "$k/deploy"
	cp -al "$2/deploy/sources" "$2/deploy/licenses" "$k/deploy/" && ok "$1: its sources and licences are kept" ||
		bad "$1: can't keep its sources and licences"
}
# The printers' repositories as the release's kas file pins them: kas leaves a
# changed checkout as it is, with a warning only
REPOS=/scratch/work
pins=$(/usr/bin/python3 "$HERE/pins.py" --printers "kas/common.yml:kas/release-$V.yml") && [ -n "$pins" ] || bad "no pins in kas/release-$V.yml"
while read -r name _ _ commit; do
	[ "$(git -c safe.directory='*' -C "$REPOS/$name" rev-parse HEAD 2>/dev/null)" = "$commit" ] &&
		[ -z "$(git -c safe.directory='*' --no-optional-locks -C "$REPOS/$name" status --porcelain 2>&1)" ] ||
		bad "$REPOS/$name is not the release's ${commit:0:12}, unchanged"
done <<< "$pins"
# kiln-os: the release's commit, unchanged, with exactly the printers' files it
# pins (laid over it by scripts/kas-run.sh; git doesn't list them)
K=$REPOS/kiln-os
[ "$(git -c safe.directory='*' -C "$K" rev-parse HEAD 2>/dev/null)" = "$COMMIT" ] &&
	[ -z "$(git -c safe.directory='*' --no-optional-locks -C "$K" status --porcelain --untracked-files=no 2>&1)" ] ||
	bad "$K is not ${COMMIT:0:12}, unchanged"
if [ -f "$K/tools/printer_repos.py" ]; then
	/usr/bin/python3 -I "$K/tools/printer_repos.py" check --tree "$K" > "$X/own" 2>&1 && ok "the printers' own files: $(cat "$X/own")" ||
		bad "the printers' own files: $(head -5 "$X/own")"
fi
[ $fail = 0 ] || { echo "$JOB: FAIL"; exit 1; }
case $JOB in
ad5x)
	bitbake -c cleansstate klipper > "$W/$JOB-clean.log" 2>&1 || bad "cleansstate klipper"
	build ad5x-bitbake.log kiln-image-ad5x mc:ad5x-recovery:ad5x-bootloader || exit 1
	keep_legal ad5x "$T"; keep_legal ad5x-recovery "$TR"
	image main "$SQ"; cp "$X/i/etc/init.d/"S99ad5x-* "$X/" 2>/dev/null
	for f in S99ad5x-booted S99ad5x-install-recovery S99ad5x-update-recovery; do
		cmp -s "$K/buildroot/package/flashforge-x2600/init.d/$f" "$X/$f" && ok "$f is the commit's" || bad "$f is not the commit's"
	done
	echo "  slot: $((104857600 - $(stat -L -c %s "$SQ"))) bytes left"
	rm -rf "$X/i"; image recovery "$RQ" ;;
neptune4max)
	bitbake -c cleansstate klipper neptune4max-mcu-firmware > "$W/$JOB-clean.log" 2>&1 || bad "cleansstate klipper"
	build n4m-bitbake.log kiln-neptune4max-emmc || exit 1
	keep_legal neptune4max "$T"
	image neptune4max "$NQ" ;;
neptune4max-test)
	echo "  image $(sha256sum < "$NQ" | cut -d' ' -f1)"
	bitbake -k qemu-system-native qemu-helper-native > "$W/$JOB-natives.log" 2>&1 || bad "QEMU's native recipes"
	bitbake build-sysroots > "$W/$JOB-sysroots.log" 2>&1 || bad "build-sysroots"
	# Kiln's vendor-free check with the stock reference (unsquashfs as
	# rc-release.sh's: the owner can read the tree)
	cp -as /scratch/work/kiln-os "$X/k"
	mkdir -p "$X/k/firmware/ff-repo" "$X/k/firmware/stock-3.1.0" "$X/k/buildroot/output/host/bin"
	ln -s /scratch/work/rc6-stock/ff-repo/stock5x "$X/k/firmware/ff-repo/stock5x"
	ln -s /scratch/work/rc6-stock/stock-3.1.0/unpacked "$X/k/firmware/stock-3.1.0/unpacked"
	cat > "$X/k/buildroot/output/host/bin/unsquashfs" <<WRAP
#!/bin/sh
d= prev=
for a in "\$@"; do [ "\$prev" = -d ] && d=\$a; prev=\$a; done
$NS/unsquashfs "\$@" || exit \$?
[ -z "\$d" ] || chmod -R u+rX "\$d"
WRAP
	chmod 0755 "$X/k/buildroot/output/host/bin/unsquashfs"
	if (cd "$X/k" && PATH=$NS/python3-native:$PATH bash tools/check_vendor_free.sh "$NQ") > "$W/$JOB-vendor-free.log" 2>&1; then
		ok "vendor-free: $(tail -1 "$W/$JOB-vendor-free.log")"
	else bad "vendor-free (work/release-$V/$JOB-vendor-free.log)"; fi
	s=$(date +%s)
	timeout -k 30 3000 bash "$REPOS/meta-neptune4max/scripts/qemu-image-test.sh" > "$W/$JOB-qemu.log" 2>&1 &&
		ok "QEMU image test $(( $(date +%s) - s ))s" || bad "QEMU image test (work/release-$V/$JOB-qemu.log)"
	tail -5 "$W/$JOB-qemu.log" | cut -c1-200 | sed 's/^/  /' ;;
stage)
	bitbake build-sysroots -c build_native_sysroot > "$W/$JOB-sysroots.log" 2>&1 || bad "build-sysroots"
	{ echo "== AD5X (kas/ad5x.yml:kas/release-$V.yml)"; cat "$W/ad5x-build-config.txt"
	  echo "== Neptune 4 Max (kas/neptune4max.yml:kas/release-$V.yml)"; cat "$W/neptune4max-build-config.txt"
	  for p in $(printer_ids); do echo "== $p (kas/$p.yml:kas/release-$V.yml)"; cat "$W/$p-build-config.txt" || exit 1; done; } > "$W/build-config.txt" || bad "build configurations"
	mkdir -p /scratch/staged
	KILN_COMMIT=$COMMIT GITHUB_REPO=kilnos-labs/kiln-os BRANCH=master RUN=yocto-$V-$(date +%Y%m%d) \
		LOGS=$STAGE.logs MANIFEST_LOGS=/mnt/scratch/kiln-yocto/${STAGE#/scratch/}.logs \
		BUILD_CONFIG=$W/build-config.txt STOCK=/scratch/work/rc6-stock SOURCES_KILN_YOCTO=1 \
		timeout -k 30 3600 bash "$HERE/rc-release.sh" "$V" "$STAGE" && ok "staged in $STAGE" || bad "rc-release.sh"
	grep -vE '^ok ' "$STAGE.logs/legal-check.txt" | sed 's/^/  /' ;;
repro)	# with kas/repro.yml: empty TMPDIRs at another path
	rm -rf /scratch/tmp/repro /scratch/tmp/repro-recovery
	bitbake -C compile linux-kiln-x2600 > "$W/$JOB-kernel.log" 2>&1 || bad "kernel"
	build repro-bitbake.log kiln-image-ad5x mc:ad5x-recovery:ad5x-bootloader
	for p in kiln/deploy/images/ad5x/xImage-ad5x-6.6 kiln/deploy/images/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo \
		kiln-ad5x-recovery/deploy/images/ad5x/ad5x-recovery/rootfs.squashfs; do
		q=${p/#kiln-ad5x-recovery/repro-recovery}; q=${q/#kiln\//repro/}
		cmp -s "/scratch/tmp/$p" "/scratch/tmp/$q" && ok "identical: ${p##*/}" || bad "differs: ${p##*/}"
	done ;;
*)	# a printer of scripts/printers.sh; its image's recipe builds the recovery OS it carries
	printer "$JOB" || { echo "release-job: no job $JOB" >&2; exit 2; }
	Q=/scratch/tmp/$P_IMAGE
	bitbake -c cleansstate klipper > "$W/$JOB-clean.log" 2>&1 || bad "cleansstate klipper"
	build "$JOB-bitbake.log" "${P_CARD:-$P_RECIPE}" || exit 1
	keep_legal "$JOB" "/scratch/tmp/${P_IMAGE%%/*}"
	[ -z "$P_RIMAGE" ] || keep_legal "$JOB-recovery" "/scratch/tmp/${P_RIMAGE%%/*}"
	if [ -n "$P_CARD" ]; then	# debugfs, for the image and for rc-release.sh
		bitbake build-sysroots -c build_native_sysroot > "$W/$JOB-sysroots.log" 2>&1 || bad "build-sysroots"
	fi
	image "$JOB" "$Q"
	grep -q "\"id\": *\"$JOB\"" "$X/i/etc/kiln/device.json" && ok "$JOB: device.json is $JOB's" || bad "$JOB: another printer's device.json"
	case $Q in
	*.tar)	# no slot: files on the data partition; the image's package task checked them
		u=$(echo "${Q%/*}/$JOB-out"/*-update.tar)
		n=$(tar -xOf "$u" manifest.json 2> /dev/null | sed -n 's/.*"size": \([0-9]*\).*/\1/p')
		[ -n "$n" ] && ok "$JOB: $((n >> 20)) MB on the printer, $(stat -L -c %s "$u") bytes to download" ||
			bad "$JOB: no update file in ${Q%/*}/$JOB-out" ;;
	*)
	max=$(sed -n -e 's/^rootfs_max = "\([0-9]*\)MiB".*/\1/p' -e 's/^rootfs_max = "\([0-9]*\)GiB".*/\1*1024/p' \
		"$K/buildroot/board/$JOB/device.toml" 2>/dev/null)
	max=$((${max:-0}))
	left=$((max * 1048576 - $(stat -L -c %s "$Q")))
	[ "$left" -ge 0 ] && ok "$JOB: $left bytes left in its slot (${max} MiB)" || bad "$JOB: larger than its slot ($max MiB; 0: no rootfs_max)"
	if [ -n "$P_CARD" ]; then
		o=/scratch/tmp/$P_OUT q=$(sha256sum < "$Q" | cut -d' ' -f1)
		[ "$(xz -dc "$o/$JOB-system.ext4.xz" | sha256sum | cut -d' ' -f1)" = "$q" ] && ok "$JOB: the update is the built image" ||
			bad "$JOB: the update isn't the built image"
		# slot A of the card: the partition named rootfs
		python3 -I - "$o/$JOB-sdcard.img.xz" "$q" "$(stat -L -c %s "$Q")" <<'PY' && ok "$JOB: the card's slot A is the built image" || bad "$JOB: the card's slot A isn't the built image"
import hashlib, lzma, struct, sys
path, want, size = sys.argv[1], sys.argv[2], int(sys.argv[3])
with lzma.open(path) as f:
    head = f.read(1 << 20)
    lba, n, esz = struct.unpack_from('<QII', head, 512 + 72)
    start = None
    for i in range(n if head[512:520] == b'EFI PART' else 0):
        e = head[lba * 512 + i * esz:][:esz]
        if e[56:128].decode('utf-16-le').rstrip('\0') == 'rootfs':
            start = struct.unpack_from('<Q', e, 32)[0] * 512
    if start is None:
        sys.exit('no partition rootfs')
    f.seek(start)
    h = hashlib.sha256()
    while size > 0:
        b = f.read(min(size, 1 << 20))
        if not b:
            break
        h.update(b)
        size -= len(b)
sys.exit(h.hexdigest() != want)
PY
	fi ;;
	esac
	if [ -n "$P_RIMAGE" ]; then
		cmp -s "$X/i/usr/share/ad5x/recovery/rootfs.squashfs" "/scratch/tmp/$P_RIMAGE" && ok "$JOB carries the built recovery" ||
			bad "$JOB doesn't carry the built recovery"
		rm -rf "$X/i"; image recovery "/scratch/tmp/$P_RIMAGE"
	fi ;;
esac
echo "$JOB: $([ $fail = 0 ] && echo PASS || echo FAIL)"
exit $fail
