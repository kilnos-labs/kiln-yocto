#!/bin/bash
# The kas command of a build, in the kas container as root (its entry script
# changes to the build user); scripts/tower-build.sh starts it:
#   kas-run.sh KAS-ARGUMENT...
# KILN_OVERLAY=1: kiln-os pins the printers' repositories, so kas checks out
# first and the printers' own files are laid over kiln-os
# (scripts/kiln-overlay.sh) before the command runs. An earlier job's files
# come out first in any case: kas would leave those the new commit lacks.
set -euo pipefail
HERE=$(dirname "$(realpath "$0")") W=${KAS_WORK_DIR:?}
own() { gosu "$USER_ID:$GROUP_ID" env HOME=/tmp bash "$HERE/kiln-overlay.sh" "$@"; }
own --clean "$W/kiln-os"
if [ "${KILN_OVERLAY:-}" = 1 ]; then
	chain=
	for a in "$@"; do case $a in *' '*) ;; *.yml|*.yml:*) chain=$a; break ;; esac; done
	[ -n "$chain" ] || { echo "kas-run: no kas file in: $*" >&2; exit 2; }
	/container-entrypoint checkout --skip setup_environ --skip write_bbconfig "$chain"
	own "$W/kiln-os" "$W"
fi
exec /container-entrypoint "$@"
