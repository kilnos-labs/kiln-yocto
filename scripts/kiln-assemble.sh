#!/bin/bash
# The Kiln tree of a build, put together as one commit: kiln-os at COMMIT
# with the printers' own files (the folder kiln-os/ of their repositories)
# laid over it by Kiln's tools/printer_repos.py. The recipes then read one
# tree (KILN_SRC) and need no change. Off unless scripts/tower-build.sh runs
# with KILN_ASSEMBLE=1.
#   kiln-assemble.sh OUT TREE COMMIT REPOS NAME=COMMIT...
# OUT: a new folder, a clone of TREE with the result on a branch; REPOS/NAME:
# a clone of each repository; NAME=COMMIT: kas/printers.yml's pins, which
# Kiln's tools/printer-repos.toml must agree with. Prints "BRANCH COMMIT";
# COMMIT itself (and the branch "-") when Kiln takes nothing from them yet.
# The same inputs give the same commit: its parent is COMMIT, its date the
# newest of COMMIT's and the repositories' commits.
set -euo pipefail
OUT=$1 TREE=$2 COMMIT=$3 REPOS=$4; shift 4
die() { echo "kiln-assemble: $*" >&2; exit 1; }
git -C "$TREE" cat-file -e "$COMMIT^{commit}" || die "no commit $COMMIT in $TREE"
git -C "$TREE" cat-file -e "$COMMIT:tools/printer-repos.toml" 2>/dev/null || { echo "- $COMMIT"; exit 0; }
pinned=$(git -C "$TREE" show "$COMMIT:tools/printer-repos.toml" | python3 -I -c '
import sys, tomllib
for name, r in tomllib.loads(sys.stdin.read()).get("repos", {}).items():
    if r.get("commit"): print(name + "=" + r["commit"])')
[ -n "$pinned" ] || { echo "- $COMMIT"; exit 0; }
date=$(git -C "$TREE" log -1 --format=%ct "$COMMIT") msg=
for p in $pinned; do
	case " $* " in *" $p "*) ;; *) die "Kiln pins $p, kas/printers.yml another commit ($*)" ;; esac
	t=$(git -C "$REPOS/${p%%=*}" log -1 --format=%ct "${p#*=}") || die "no $p in $REPOS"
	[ "$t" -le "$date" ] || date=$t
	msg+="${p%%=*} ${p#*=}"$'\n'
done
git -c advice.detachedHead=false clone -q --shared --no-checkout "$TREE" "$OUT"
git -C "$OUT" -c advice.detachedHead=false checkout -q "$COMMIT"
(cd "$OUT" && python3 tools/printer_repos.py overlay --repos "$REPOS") >&2
(cd "$OUT" && python3 tools/printer_repos.py list) | cut -d' ' -f2- |
	git -C "$OUT" -c core.quotePath=false add -f --pathspec-from-file=-
[ -z "$(git -C "$OUT" status --porcelain | grep -v '^A ')" ] || die "the overlay changed files of kiln-os"
b=$(GIT_AUTHOR_NAME="Kiln OS build" GIT_AUTHOR_EMAIL=build@kiln.invalid GIT_AUTHOR_DATE="$date +0000" \
	GIT_COMMITTER_NAME="Kiln OS build" GIT_COMMITTER_EMAIL=build@kiln.invalid GIT_COMMITTER_DATE="$date +0000" \
	git -C "$OUT" commit-tree "$(git -C "$OUT" write-tree)" -p "$COMMIT" \
	-m "kiln-os ${COMMIT:0:12} with the printers' own files" -m "$msg")
git -C "$OUT" branch "assembled-${b:0:12}" "$b"
echo "assembled-${b:0:12} $b"
