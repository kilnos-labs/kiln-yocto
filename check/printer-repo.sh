#!/bin/bash
# The pull request check of a printer repository (meta-ad5x, kiln-x2600 ...),
# also for a maintainer's own machine. Parse level only: kas fetches the
# pinned repositories and resolves the kas files, check/printer-repo.py reads
# the files. No BitBake, no build, no secrets.
#
# usage: check/printer-repo.sh NAME REPO 'MACHINE ...' [BASE]
#   NAME      the repository's name (meta-creator5)
#   REPO      its checkout: the files as they are there, committed or not
#             for kas, the committed ones for the file checks
#   MACHINE   kas/MACHINE.yml of this kiln-yocto that builds with it
#   BASE      a commit of REPO: lines added since then are checked for
#             private network addresses
# Run from a clone of kiln-yocto (not a git worktree: kas needs a whole .git in
# its container): that commit is the pin. It names the other repositories'
# commits (kas/printers.yml, the same as kiln-os's tools/printer-repos.toml)
# and kiln-os's (kas/common.yml).
#   KAS_IMAGE           the kas container (default: the build machine's)
#   KILN_CHECK_WORK     a folder for the fetched repositories, kept
#                       (default: a temporary one, removed)
#   KILN_CHECK_KILN_OS  a kiln-os checkout of your own instead of the pinned
set -euo pipefail
KAS_IMAGE=${KAS_IMAGE:-ghcr.io/siemens/kas/kas@sha256:4b210b0be3c887875973c4f4c35470b4ecf3edd2346c9de1bdd33feae5b86e94} # kas 5.5
die() { echo "printer-repo: $*" >&2; exit 2; }
[ $# -ge 3 ] && [ $# -le 4 ] || die "usage: check/printer-repo.sh NAME REPO 'MACHINE ...' [BASE]"
NAME=$1 MACHINES=$3 BASE=${4:-}
[[ $NAME =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "NAME: a repository name"
[[ $MACHINES =~ ^[a-z0-9]+([\ -][a-z0-9]+)*$ ]] || die "MACHINE: names as in kas/, with spaces between"
[ -z "$BASE" ] || [[ $BASE =~ ^[0-9a-f]{40}$ ]] || die "BASE: a 40-digit commit"
REPO=$(cd "$2" && pwd) || die "no folder $2"
TOP=$(cd "$(dirname "$0")/.." && pwd)
[ -d "$TOP/.git" ] || die "$TOP is not a clone of kiln-yocto (git clone it; a worktree doesn't work)"
grep -Eq "^  $NAME:\$" "$TOP/kas/printers.yml" || die "$NAME is not in kas/printers.yml"

over=$TOP/kas/.printer-repo-check.yml
if [ -n "${KILN_CHECK_WORK:-}" ]; then
	mkdir -p "$KILN_CHECK_WORK"; work=$(cd "$KILN_CHECK_WORK" && pwd); keep=1
else
	work=$(mktemp -d); keep=
fi
# shellcheck disable=SC2329  # the trap calls it
cleanup() { rm -f "$over"; [ -n "$keep" ] || rm -rf "$work"; }
trap cleanup EXIT
mkdir -p "$work/printers" "$work/kas"

# This repository as it is in REPO, not its pinned commit (kas: no url, no
# version control). The file is beside the others: kas wants one repository
cat > "$over" <<YML
header:
  version: 23
repos:
  $NAME:
    url: null
    branch: null
    path: /pr
YML

kas() {	# WORK ARGS...: kas in its container, this kiln-yocto and REPO read-only
	local w=$1; shift
	docker run --rm --user root -e USER_ID="$(id -u)" -e GROUP_ID="$(id -g)" -e KAS_WORK_DIR=/work \
		-v "$TOP:/repo:ro" -v "$REPO:/pr:ro" -v "$w:/work" -w /repo "$KAS_IMAGE" "$@"
}

echo "printer-repo: $NAME with kiln-yocto $(git -C "$TOP" rev-parse HEAD 2>/dev/null || echo '(no git)')"
rc=0
echo; echo "kas: the printers' repositories at their pins (kas/printers.yml)"
kas "$work/printers" checkout --skip setup_environ --skip write_bbconfig kas/printers.yml:kas/.printer-repo-check.yml \
	> "$work/printers.log" 2>&1 || { cat "$work/printers.log"; die "kas checkout kas/printers.yml"; }
echo "  ok"
for m in $MACHINES; do
	echo; echo "kas dump kas/$m.yml"
	[ -f "$TOP/kas/$m.yml" ] || { echo "  no kas/$m.yml in this kiln-yocto"; rc=1; continue; }
	if ! kas "$work/kas" dump "kas/$m.yml:kas/.printer-repo-check.yml" > "$work/dump-$m.yml" 2> "$work/dump-$m.log"; then
		sed 's/^/  /' "$work/dump-$m.log"; rc=1
	elif ! grep -q '^    path: /pr$' "$work/dump-$m.yml"; then
		echo "  kas/$m.yml does not use $NAME"; rc=1
	else
		echo "  ok: $(grep -c . "$work/dump-$m.yml") lines, $NAME from this checkout"
	fi
done
[ -d "$work/kas/kiln-os" ] || [ -n "${KILN_CHECK_KILN_OS:-}" ] || die "kas fetched no kiln-os"

/usr/bin/env python3 "$TOP/check/printer-repo.py" --strict --name "$NAME" --repo "$REPO" \
	--kiln-os "${KILN_CHECK_KILN_OS:-$work/kas/kiln-os}" --repos "$work/printers" ${BASE:+--base "$BASE"} || rc=1
echo
[ "$rc" = 0 ] && echo "printer-repo: $NAME: passed" || echo "printer-repo: $NAME: FAILED"
exit "$rc"
