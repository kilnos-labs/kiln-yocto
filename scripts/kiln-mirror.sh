#!/bin/bash
# A commit into one of the build machine's bare mirrors, as a git bundle (no
# credentials in builds: the kas container clones from file://):
#   kiln-mirror.sh TREE REF COMMIT          kiln-os, from the local Kiln tree
#   kiln-mirror.sh SOURCE REF COMMIT NAME   another repository (kas/printers.yml),
#       SOURCE a local clone or its public URL, fetched here without a login
#   kiln-mirror.sh --pins                   the lines "NAME URL BRANCH COMMIT"
#       on stdin (scripts/pins.py --printers): each from the clone
#       KILN_REPOS/NAME when it has the commit on that branch, else its URL
#   kiln-mirror.sh --manifest COMMIT        prints tools/printer-repos.toml of
#       the mirror's kiln-os at COMMIT, nothing when it has none
# Nothing to do when branch REF of the mirror has COMMIT already.
set -euo pipefail
if [ "$1" = --pins ]; then
	while read -r name url branch commit; do
		[ -n "$name" ] || continue
		tree=${KILN_REPOS:-}/$name
		[ -n "${KILN_REPOS:-}" ] && git -C "$tree" merge-base --is-ancestor "$commit" "$branch" 2>/dev/null || tree=$url
		"$0" "$tree" "$branch" "$commit" "$name" < /dev/null
	done
	exit 0
fi
if [ "$1" = --manifest ]; then
	[[ $2 =~ ^[0-9a-f]{40}$ ]] || { echo "kiln-mirror: bad commit $2" >&2; exit 2; }
	ssh -n unraid "set -e; g=\"git -c safe.directory=* --git-dir=/mnt/scratch/kiln-yocto/kiln-mirror/kiln-os.git\"
		f=\$(\$g ls-tree $2 tools/printer-repos.toml); [ -z \"\$f\" ] || \$g show $2:tools/printer-repos.toml"
	exit
fi
TREE=$1 REF=$2 COMMIT=$3 NAME=${4:-kiln-os}
[[ $NAME =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "kiln-mirror: bad name $NAME" >&2; exit 2; }
ROOT=/mnt/scratch/kiln-yocto
MIRROR=$ROOT/kiln-mirror/$NAME.git
# A printer's branch only moves forward: releases pin its older commits
force=; [ "$NAME" != kiln-os ] || force=+
have() {	# kas wants the commit on its branch; kiln-os's is checked below only
	if [ "$NAME" = kiln-os ]; then
		ssh -n unraid "git --git-dir=$MIRROR cat-file -e $COMMIT^{commit}" 2>/dev/null
	else
		ssh -n unraid "git -c safe.directory='*' --git-dir=$MIRROR merge-base --is-ancestor $COMMIT refs/heads/$REF" 2>/dev/null
	fi
}
have && exit 0
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
case $TREE in *://*)
	GIT_TERMINAL_PROMPT=0 git -c credential.helper= clone -q --bare --single-branch --branch "$REF" "$TREE" "$d/src.git"
	TREE=$d/src.git ;;
esac
git -C "$TREE" merge-base --is-ancestor "$COMMIT" "$REF" ||
	{ echo "kiln-mirror: $COMMIT is not on $REF of $1" >&2; exit 1; }
# shellcheck disable=SC2046
git -C "$TREE" bundle create "$d/$NAME.bundle" "$REF" \
	$(git -C "$TREE" tag --merged "$REF" | sed 's#^#refs/tags/#') 2>/dev/null
scp -q "$d/$NAME.bundle" "unraid:$ROOT/$NAME.bundle"
ssh -n unraid "set -e; [ -d $MIRROR ] || git init -q --bare $MIRROR
	git --git-dir=$MIRROR fetch -q $ROOT/$NAME.bundle '${force}refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*'
	rm $ROOT/$NAME.bundle; chown -R 1000:100 $MIRROR
	git --git-dir=$MIRROR cat-file -e $COMMIT^{commit}"
echo "kiln-mirror: $NAME ${COMMIT:0:12} from $1"
