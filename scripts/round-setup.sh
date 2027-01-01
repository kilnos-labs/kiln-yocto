#!/bin/bash
# A test round's folder for scripts/kiln-tests.sh; runs on the build machine
# itself (scripts/release.sh sends it there):
#   round-setup.sh gate ROUND COMMIT [REPO...]
#                                      the tested Kiln commit, the printers'
#                                      repositories it pins, the scripts
#   round-setup.sh images ROUND        the built images, copied in
#   round-setup.sh clean ROUND         the images and stock references away
#                                      (the logs stay)
set -euo pipefail
WHAT=$1 ROUND=$2
Y=${KILN_YOCTO_ROOT:-/mnt/scratch/kiln-yocto}
TB=${KILN_TESTBUILD_ROOT:-/mnt/scratch/kiln-testbuild}
STOCK=${KILN_STOCK:-/mnt/scratch/kiln-builder/repo/firmware}
[[ $ROUND =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "round-setup: bad round name $ROUND" >&2; exit 2; }
R=$TB/yocto-tests/$ROUND
case $WHAT in
gate)
	COMMIT=$3
	[ ! -e "$R" ] || { echo "round-setup: $R exists" >&2; exit 1; }
	mkdir -p "$R/smoke-lib" "$R/logs" "$R/tmp" "$R/firmware/ff-repo" "$R/firmware/stock-3.1.0/unpacked"
	git -c safe.directory='*' clone -q --no-checkout "$Y/kiln-mirror/kiln-os.git" "$R/kiln-os"
	git -C "$R/kiln-os" -c safe.directory='*' -c advice.detachedHead=false checkout -q "$COMMIT"
	# their files are laid over each copy of kiln-os a test makes
	# (scripts/kiln-overlay.sh, in the test container: no Python here)
	mkdir "$R/printers"
	for p in "${@:4}"; do
		[[ $p =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "round-setup: bad name $p" >&2; exit 2; }
		git -c safe.directory='*' clone -q "$Y/kiln-mirror/$p.git" "$R/printers/$p"
	done
	cp -r "$Y/src/scripts" "$R/scripts"
	cp -r "$Y/src/meta-kiln/lib/kiln" "$R/smoke-lib/"
	cp -r "$Y/work/bitbake/lib" "$R/bitbake-lib"
	# Flashforge's files, for the tests only: gone again with "clean"
	cp -a "$STOCK/ff-repo/stock5x" "$R/firmware/ff-repo/"
	cp -a "$STOCK/stock-3.1.0/unpacked/kernel-2.0.1" "$R/firmware/stock-3.1.0/unpacked/"
	find "$R/smoke-lib" "$R/bitbake-lib" -name __pycache__ -prune -exec rm -rf {} +
	echo "round $ROUND: kiln-os $(git -C "$R/kiln-os" -c safe.directory='*' rev-parse --short=8 HEAD)" ;;
images)
	[ -d "$R/kiln-os" ] || { echo "round-setup: no $R (gate first)" >&2; exit 1; }
	rm -rf "$R/t" "$R/tr" "$R/n4m" "$R/dl"
	D=$Y/tmp/kiln/deploy/images
	MSD=$(cd "$Y/tmp/kiln/work" && ls -d all-kiln-linux/moonraker/*/sources/moonraker-* | head -1)
	mkdir -p "$R/t/deploy/images/ad5x" "$R/tr/deploy/images/ad5x" "$R/t/work/$MSD" "$R/dl" "$R/n4m" \
		"$R/t/sysroots/x86_64/usr/bin/python3-native" "$R/t/sysroots/x86_64/usr/share"
	cp -L "$D/ad5x/kiln-image-ad5x-ad5x.rootfs.squashfs-lzo" "$D/ad5x/kiln-image-ad5x-ad5x.rootfs.tar" "$R/t/deploy/images/ad5x/"
	cp -rL "$Y/tmp/kiln-ad5x-recovery/deploy/images/ad5x/ad5x-recovery" "$R/tr/deploy/images/ad5x/"
	(cd "$Y/tmp/kiln/work/$MSD" && tar --exclude=./patches --exclude=./.pc -cf - .) | tar -xf - -C "$R/t/work/$MSD"
	ln -s /usr/bin/python3 "$R/t/sysroots/x86_64/usr/bin/python3-native/python3"
	cp -rL "$Y/tmp/kiln/sysroots/x86_64/usr/share/kiln-fonts-noto" "$R/t/sysroots/x86_64/usr/share/"
	cp "$Y/downloads/git2_github.com.Arksine.moonraker.git.tar.gz" "$R/dl/"
	cp -L "$D/neptune4max/neptune4max-out/neptune4max-system.squashfs" "$R/n4m/"
	(cd "$R" && sha256sum t/deploy/images/ad5x/*.squashfs-lzo tr/deploy/images/ad5x/ad5x-recovery/rootfs.squashfs n4m/*.squashfs) | tee "$R/images.sha256" ;;
clean)
	[ -d "$R/logs" ] || { echo "round-setup: no round $R" >&2; exit 1; }
	for d in t tr n4m dl tmp firmware bitbake-lib smoke-lib; do rm -rf "${R:?}/$d"; done
	echo "round $ROUND: only its logs, scripts and kiln-os are left" ;;
*)	echo "round-setup: gate, images or clean" >&2; exit 2 ;;
esac
