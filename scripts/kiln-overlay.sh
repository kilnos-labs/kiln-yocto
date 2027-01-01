#!/bin/bash
# The printers' own files laid over a checkout of kiln-os, by its own
# tools/printer_repos.py: the folder kiln-os/ of each repository that the
# checkout's tools/printer-repos.toml pins, at the pinned commit. Nothing to
# do, and nothing done, while it pins none.
#   kiln-overlay.sh TREE REPOS     REPOS/NAME: a clone of each repository
#   kiln-overlay.sh --clean TREE   takes an earlier overlay's files out again
# The files are not committed: HEAD stays the kiln-os commit, so everything
# that names a commit or its date (/etc/kiln-version, manifest.txt) names the
# real one.
set -euo pipefail
die() { echo "kiln-overlay: $*" >&2; exit 1; }
# the clones can belong to another user
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'
if [ "$1" = --clean ]; then
	TREE=$2
	[ -d "$TREE/.git" ] && [ -f "$(cd "$TREE" && realpath "$(git rev-parse --git-path kiln-printer-repos.json)")" ] || exit 0
	python3 -I "$TREE/tools/printer_repos.py" clean --tree "$TREE" || die "can't take the old files out of $TREE"
	exit 0
fi
TREE=$1 REPOS=$2
[ -f "$TREE/tools/printer-repos.toml" ] || exit 0
n=$(python3 -I -c '
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    print(sum("commit" in r for r in tomllib.load(f).get("repos", {}).values()))' "$TREE/tools/printer-repos.toml")
[ "$n" -gt 0 ] || exit 0
python3 -I "$TREE/tools/printer_repos.py" overlay --tree "$TREE" --repos "$REPOS" || die "the printers' files don't fit"
python3 -I "$TREE/tools/printer_repos.py" check --tree "$TREE" || die "the printers' files are not as pinned"
