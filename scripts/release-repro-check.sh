#!/bin/bash
# Release files reproducible: make the AD5X release files twice from the
# same images (meta-ad5x's scripts/ad5x-release-files.sh, at the pinned commit,
# into two scratch folders) and compare
# them byte for byte; also a listing of what differs, if anything
# (zip entries: order, dates, extra fields; .swu cpio headers).
# Runs inside the kas container after the image build, like
# ad5x-release-files.sh. Touches only its two scratch folders.
#   release-repro-check.sh [WORKDIR]
# Exit 0: identical; 1: they differ or a run failed.
set -uo pipefail
here=$(dirname "$(realpath "$0")")
W=${1:-/scratch/work/release-repro}
T=${T:-/scratch/tmp/kiln}
PY=$T/sysroots/x86_64/usr/bin/python3-native/python3
rm -rf "$W" && mkdir -p "$W"
for r in a b; do
	bash "${REPOS:-/scratch/work}/meta-ad5x/scripts/ad5x-release-files.sh" "$W/$r" > "$W/$r.log" 2>&1 ||
		{ echo "release-repro-check: run $r failed, see $W/$r.log"; exit 1; }
	[ $r = a ] && sleep 2	# a later second: unfixed time stamps would differ
done
rc=0
for f in $(cd "$W/a" && ls); do
	case $f in *.log) continue ;; esac
	if cmp -s "$W/a/$f" "$W/b/$f"; then
		echo "same      $f $(sha256sum < "$W/a/$f" | cut -c1-16)"
	else
		echo "DIFFERENT $f"; rc=1
	fi
done
[ $rc = 0 ] || "$PY" -I "$here/release-diff.py" "$W/a" "$W/b"
echo "release-repro-check: $([ $rc = 0 ] && echo PASS || echo FAIL)"
exit $rc
