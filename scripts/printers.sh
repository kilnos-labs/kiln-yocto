# shellcheck shell=bash
# The printers of a release besides the AD5X and the Neptune 4 Max, a line
# each (sourced by release.sh, release-job.sh, rc-release.sh; staged-check.sh
# gets it on its stdin). One more printer: a line here, kas/ID.yml, and in
# Kiln buildroot/board/ID/device.toml (docs/releasing.md, "One more
# printer"), which names its files and their formats.
#   ID          Kiln's device id, kas/ID.yml's machine
#   IMAGE       the system image's recipe, and the image under TMPDIR's parent
#   RECOVERY    the recovery OS's recipe and image, its TMPDIR first in the
#               path; - - for a printer whose recovery isn't in its update
#   CARD        the recipe that makes a card image and the compressed update
#               from IMAGE (built in its place; results in ID-out beside
#               IMAGE); - or nothing for a printer without one
#   LEGAL       recipes in the release's files but not in IMAGE's manifest
#               (a boot loader), for the licences file: A,B
# An IMAGE that is a .tar: a printer that keeps its system as a folder
# (device.toml package = "tar"; no slot, so no rootfs_max)
PRINTERS="
creator5 kiln-image-creator5 kiln/deploy/images/creator5/kiln-image-creator5-creator5.rootfs.squashfs-lzo kiln-image-creator5-recovery kiln-creator5-recovery/deploy/images/creator5/creator5-recovery/rootfs.squashfs
snapmakeru1 kiln-image-snapmakeru1 kiln/deploy/images/snapmakeru1/kiln-image-snapmakeru1-snapmakeru1.rootfs.squashfs-zst - -
flsunt1 kiln-image-flsunt1 kiln/deploy/images/flsunt1/kiln-image-flsunt1-flsunt1.rootfs.ext4 - - kiln-flsunt1-card u-boot-kiln-flsunt1,rkbin-flsunt1
flsunv400 kiln-image-flsunv400 kiln/deploy/images/flsunv400/kiln-image-flsunv400-flsunv400.rootfs.ext4 - - kiln-flsunv400-card u-boot-kiln-flsunv400
ad5m kiln-image-ad5m kiln/deploy/images/ad5m/kiln-image-ad5m-ad5m.rootfs.tar - -
"
printer_ids() { echo "$PRINTERS" | awk 'NF { printf "%s ", $1 }'; }
# printer ID: its line in P_RECIPE P_IMAGE P_RRECIPE P_RIMAGE P_CARD P_LEGAL
# (the last four empty without one), and P_OUT, CARD's results; false for
# another printer
printer() {
	local l
	l=$(echo "$PRINTERS" | awk -v id="$1" '$1 == id') && [ -n "$l" ] || return 1
	# shellcheck disable=SC2034  # for the scripts that source this
	read -r _ P_RECIPE P_IMAGE P_RRECIPE P_RIMAGE P_CARD P_LEGAL <<< "$l"
	[ "$P_RRECIPE" != - ] || P_RRECIPE='' P_RIMAGE=''
	[ "$P_CARD" != - ] || P_CARD=''
	[ "$P_LEGAL" != - ] || P_LEGAL=''
	# shellcheck disable=SC2034
	P_OUT=${P_CARD:+${P_IMAGE%/*}/$1-out}
}
# old_names VERSION: has it the update files under their names from before
# v1.3.0-rc6 too? The stable releases up to v1.3.1 had them
# (kiln-os, docs/releasing.md "File names")
old_names() {
	case $1 in *-*) return 1 ;; v1.[0-2].*|v1.3.[01]) return 0 ;; esac
	return 1
}
