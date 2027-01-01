#!/bin/bash
# Are the printers' commits in kas/printers.yml the ones the pinned kiln-os
# (kas/common.yml) names in its tools/printer-repos.toml? That file decides
# them; scripts/pins.py --write puts its commits into kas/printers.yml.
# Nothing is asked of a repository without a commit there. Reads one commit
# of kiln-os from its public address, without a login.
#   check/pins.sh [MANIFEST]   with MANIFEST: that file instead
set -euo pipefail
cd "$(dirname "$0")/.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
m=${1:-}
if [ -z "$m" ]; then
	read -r _ url _ commit <<< "$(scripts/pins.py kas/common.yml | grep '^kiln-os ')"
	git init -q "$d/k"
	GIT_TERMINAL_PROMPT=0 git -C "$d/k" -c credential.helper= fetch -q --depth 1 "$url" "$commit"
	m=$d/manifest
	f=$(git -C "$d/k" ls-tree FETCH_HEAD tools/printer-repos.toml)
	[ -z "$f" ] || git -C "$d/k" show FETCH_HEAD:tools/printer-repos.toml > "$m"
	touch "$m"
	echo "kiln-os ${commit:0:12}"
fi
names=$(scripts/pins.py --check "$m" kas/printers.yml)
[ -n "$names" ] && echo "as kiln-os pins them:" $names || echo "kiln-os pins no printer's repository yet: nothing to compare"
