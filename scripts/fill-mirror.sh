#!/bin/sh
# Copies the result of kas/populate-mirror.yml (DL_DIR /scratch/dl-populate) into the source
# mirror on the storage pool. Run on the laptop; works over `ssh unraid`.
#   scripts/tower-build.sh build kas/populate-mirror.yml -- --runall=fetch \
#       kiln-neptune4max-emmc mc:recovery:kiln-image-neptune4max-recovery
#   scripts/fill-mirror.sh
# The file:// premirror leaves symlinks into /scratch/downloads (the container path of
# /mnt/scratch/kiln-yocto/downloads); they are resolved to real files here, so the mirror
# does not depend on the scratch downloads. Left out: git2/ clones (BB_GENERATE_MIRROR_TARBALLS
# wrote git2_*.tar.gz for each), *.done, *.lock. The uninative tarball goes to the top level
# (mirror lookups use the file name).
set -eu
ssh unraid 'set -eu
M=/mnt/storage/kiln-yocto/downloads-mirror
SC=/mnt/scratch/kiln-yocto
mkdir -p "$M"
cd "$SC/dl-populate"
bad=0
for f in $(find . -maxdepth 1 \( -type f -o -type l \) ! -name "*.done" ! -name "*.lock" -printf "%f\n"); do
	if [ -L "$f" ]; then
		t=$(readlink "$f"); src="$SC/${t#/scratch/}"
	else
		src="$f"
	fi
	if [ -f "$src" ]; then
		cmp -s "$src" "$M/$f" 2>/dev/null || { rm -f "$M/$f"; cp "$src" "$M/$f"; }
	else
		echo "MISSING $f"; bad=$((bad + 1))
	fi
done
for l in uninative/*/*; do
	case "$l" in *.done) continue ;; esac
	t=$(readlink -f "$l" 2>/dev/null || true)
	[ -L "$l" ] && t="$SC/$(readlink "$l" | sed "s|^/scratch/||")"
	cp "$t" "$M/$(basename "$l")"
done
chown -R 1000:100 "$M"
echo "missing=$bad links=$(find "$M" -type l | wc -l) files=$(ls "$M" | wc -l) size=$(du -sh --apparent-size "$M" | cut -f1)"
[ "$bad" -eq 0 ]'
