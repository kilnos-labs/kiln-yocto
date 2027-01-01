#!/bin/bash
# The commits that have to move once a Kiln OS version is published
# (docs/releases.md, "After the publish"). Two steps, one pull request of this
# repository between them. Edits files and prints what to do with them: no
# commit, no push, and no write to GitHub.
#   scripts/after-publish.sh kiln-os VERSION
#       kas/common.yml: kiln-os at the published commit of VERSION and the
#       public branch it is on; kas/printers.yml: the printers' commits that
#       this commit's tools/printer-repos.toml names
#   scripts/after-publish.sh printers FOLDER
#       FOLDER/NAME, a clone of each repository of kas/printers.yml:
#       .github/workflows/check.yml at the newest commit of kiln-yocto's
#       public main, in both places. Refused until the first step is there
# Reads GitHub without a login. KILN_OS_URL, KILN_YOCTO_URL: other addresses
# (for check/test_after_publish.py).
set -euo pipefail
cd "$(dirname "$0")/.."
OS=${KILN_OS_URL:-https://github.com/kilnos-labs/kiln-os.git}
YOCTO=${KILN_YOCTO_URL:-https://github.com/kilnos-labs/kiln-yocto.git}
usage() { sed -n '2,18p' "$0" | sed 's/^# \?//'; exit 2; }
stop() { echo "after-publish: $*" >&2; exit 1; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
fetch() {	# DIR URL REFSPEC...: history and folders, files when they are read
	local g=$1 u=$2; shift 2
	git init -q --bare "$g" && git -C "$g" remote add origin "$u" &&
		git -C "$g" config remote.origin.promisor true && git -C "$g" config remote.origin.partialclonefilter blob:none &&
		GIT_TERMINAL_PROMPT=0 git -C "$g" -c credential.helper= fetch -q --filter=blob:none origin "$@"
}
[ $# = 2 ] || usage
case $1 in
kiln-os)
	V=$2
	[[ $V =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.?[0-9]+)?$ ]] || stop "bad version $V"
	[ -z "$(git status --porcelain -- kas)" ] || stop "kas/ has changes: commit them first"
	fetch "$d/os" "$OS" "refs/tags/$V:refs/tags/$V" '+refs/heads/*:refs/heads/*' || stop "$V is not on $OS: published?"
	commit=$(git -C "$d/os" rev-parse "refs/tags/$V^{commit}")
	branch=
	# a test version is on development only, a stable one on main
	for b in development main; do
		[ -n "$branch" ] || ! git -C "$d/os" merge-base --is-ancestor "$commit" "refs/heads/$b" 2>/dev/null || branch=$b
	done
	[ -n "$branch" ] || stop "$V (${commit:0:12}) is on neither development nor main of $OS"
	git -C "$d/os" show "$commit:tools/printer-repos.toml" > "$d/pins" 2>/dev/null ||
		stop "$V has no tools/printer-repos.toml: from before the printers' repositories"
	git show HEAD:kas/printers.yml > "$d/old"
	undo() { git checkout -q -- kas/common.yml kas/printers.yml; stop "$*: nothing changed"; }
	# what the release was built from, when its file is here
	if [ -f "kas/release-$V.yml" ]; then
		scripts/pins.py --check "$d/pins" "kas/common.yml:kas/release-$V.yml" > /dev/null ||
			stop "the public $V pins other commits than kas/release-$V.yml, which it was built from"
	else
		echo "after-publish: note: no kas/release-$V.yml here to compare with"
	fi
	python3 - "$V" "$branch" "$commit" <<'PY' || undo "kas/common.yml"
import re, sys
v, branch, commit = sys.argv[1:]
p = 'kas/common.yml'
t = open(p, encoding='utf-8').read()
t, n = re.subn(r'(?m)^(    url: "https://github\.com/kilnos-labs/kiln-os\.git"\n)(?:    #.*\n)*    branch: .*\n    commit: .*\n',
               lambda m: m[1] + '''    # Kiln OS %s, and its public branch. scripts/after-publish.sh moves it,
    # together with kas/printers.yml, once a version is published; a release's
    # kas file (kas/release-*.yml) pins its own. The recipes' versions
    # (Moonraker, kiln-host) belong to this commit's patches: they move together
    branch: %s
    commit: %s
''' % (v, branch, commit), t)
if n != 1:
    sys.exit('after-publish: no kiln-os entry as expected in ' + p)
open(p, 'w', encoding='utf-8').write(t)
PY
	names=$(scripts/pins.py --write "$d/pins") || undo "kas/printers.yml"
	[ -n "$names" ] || undo "$V pins no repository"
	git -C "$d/os" cat-file -e "$commit:tools/printer_repos.py" || undo "$V has no tools/printer_repos.py"
	git --no-pager diff --stat -- kas
	echo "after-publish: kiln-os $V ${commit:0:12} ($branch), with" $names
	cat <<NEXT
Next:
  1. check/pins.sh
  2. commit kas/common.yml and kas/printers.yml, pull request, merge it to main
  3. scripts/after-publish.sh printers FOLDER
NEXT
	;;
printers)
	F=$(cd "$2" 2>/dev/null && pwd) || stop "no folder $2"
	fetch "$d/yocto" "$YOCTO" '+refs/heads/main:refs/heads/main' || stop "no main of $YOCTO"
	commit=$(git -C "$d/yocto" rev-parse refs/heads/main)
	git -C "$d/yocto" cat-file -e "$commit:.github/workflows/printer-repo.yml" || stop "kiln-yocto's main has no printer-repo.yml"
	# That commit, not this checkout, is what the checks read
	git -C "$d/yocto" worktree add -q --detach "$d/main" "$commit"
	read -r _ _ _ oscommit <<< "$("$d/main/scripts/pins.py" kas/common.yml | grep '^kiln-os ')"
	fetch "$d/os" "$OS" '+refs/heads/*:refs/heads/*' || stop "can't read $OS"
	git -C "$d/os" show "$oscommit:tools/printer-repos.toml" > "$d/pins" 2>/dev/null ||
		stop "kiln-yocto's main (${commit:0:12}) has kiln-os ${oscommit:0:12}, which pins no printer's repository: first \"after-publish.sh kiln-os VERSION\", merged"
	names=$("$d/main/scripts/pins.py" --check "$d/pins" kas/printers.yml)
	[ -n "$names" ] || stop "kiln-os ${oscommit:0:12} pins no printer's repository"
	# all of them first, then the edits
	for n in $names; do
		c=$F/$n/.github/workflows/check.yml
		[ -f "$c" ] || stop "no $c (the commit with the check has to be in that clone's branch)"
		[ -z "$(git -C "$F/$n" status --porcelain)" ] || stop "$F/$n has changes"
		[ "$(grep -cE '^    uses: kilnos-labs/kiln-yocto/\.github/workflows/printer-repo\.yml@[0-9a-f]{40}$' "$c")" = 1 ] &&
			[ "$(grep -cE '^      kiln-yocto: [0-9a-f]{40}$' "$c")" = 1 ] &&
			[ "$(grep -oE '[0-9a-f]{40}' "$c" | wc -l)" = 2 ] || stop "$c: not the two lines with a commit that this script knows"
	done
	for n in $names; do
		sed -i -E "s/^(    uses: .*@|      kiln-yocto: )[0-9a-f]{40}\$/\1$commit/" "$F/$n/.github/workflows/check.yml"
		echo "  $n: $(git -C "$F/$n" diff --quiet && echo "already at" || echo "check.yml at") ${commit:0:12}"
	done
	cat <<NEXT
after-publish: kiln-yocto ${commit:0:12} in both places of each check.yml
Next, for each repository: commit .github/workflows/check.yml, pull request,
see the check pass there, merge. Its pin in kiln-os doesn't move for this.
NEXT
	;;
*) usage ;;
esac
