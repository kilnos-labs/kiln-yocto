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
# An IMAGE that is a .tar: a printer that keeps its system as a folder
# (device.toml package = "tar"; no slot, so no rootfs_max)
PRINTERS="
creator5 kiln-image-creator5 kiln/deploy/images/creator5/kiln-image-creator5-creator5.rootfs.squashfs-lzo kiln-image-creator5-recovery kiln-creator5-recovery/deploy/images/creator5/creator5-recovery/rootfs.squashfs
ad5m kiln-image-ad5m kiln/deploy/images/ad5m/kiln-image-ad5m-ad5m.rootfs.tar - -
"
printer_ids() { echo "$PRINTERS" | awk 'NF { printf "%s ", $1 }'; }
# printer ID: its line in P_RECIPE P_IMAGE P_RRECIPE P_RIMAGE (the last two
# empty without one); false for another printer
printer() {
	local l
	l=$(echo "$PRINTERS" | awk -v id="$1" '$1 == id') && [ -n "$l" ] || return 1
	# shellcheck disable=SC2034  # for the scripts that source this
	read -r _ P_RECIPE P_IMAGE P_RRECIPE P_RIMAGE <<< "$l"
	[ "$P_RRECIPE" != - ] || P_RRECIPE='' P_RIMAGE=''
}
