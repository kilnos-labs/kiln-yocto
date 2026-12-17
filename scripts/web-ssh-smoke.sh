#!/bin/bash
# Web and SSH smoke check of an image's own nginx and dropbear, under
# qemu-user, without booting the image (the AD5X has no system QEMU):
# 1. nginx: Kiln's tools/test_webui_nginx.sh, unchanged, with the image's
#    nginx binary in place of a laptop nginx (the image's nginx.conf,
#    S61ad5x-web, ad5x-webui, Fluidd/Mainsail switching, gzip_static and
#    gunzip, the service worker cookie), and then the image's own Fluidd
#    and Mainsail files served by it: index.html byte for byte, a gzipped
#    asset unpacked for a browser without gzip.
# 2. dropbear: the image's dropbearkey makes a host key; the image's
#    dropbear (-s: no passwords, as Kiln runs it) accepts a key login and
#    refuses the same key once authorized_keys is group-writable (dropbear
#    2026.95 checks the file again) and a password. A test user with this
#    process's uid is added to a copy of the image's passwd/shadow (dropbear
#    not run as root only logs in its own user). The login itself is read
#    from dropbear's log ("Pubkey auth succeeded"): the session's shell is
#    a target binary, which qemu-user doesn't start without binfmt_misc.
#   web-ssh-smoke.sh ROOTFS(dir or squashfs) QEMU KILN [LOGDIR]
# ROOTFS is unpacked into a temporary copy (nothing in it changes); QEMU is
# qemu-mipsel(-static) or qemu-aarch64(-static); KILN the Kiln tree the
# image was built from. Needs curl, ssh, ssh-keygen, bwrap (with user
# namespaces when run as root), unsquashfs (for a squashfs): kiln-testbuild
# has them all, the kas container lacks bwrap and unsquashfs. Exit 0:
# every check passed.
set -u
ROOT=$1 QEMU=$2 KILN=$3
LOGD=${4:-}
[ -z "$LOGD" ] || mkdir -p "$LOGD"
die() { echo "web-ssh-smoke: $*" >&2; exit 2; }
for t in curl ssh ssh-keygen; do command -v $t > /dev/null || die "needs $t"; done
[ -x "$QEMU" ] || die "no $QEMU"
[ -f "$KILN/tools/test_webui_nginx.sh" ] || die "no $KILN/tools/test_webui_nginx.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/web-ssh-smoke.XXXXXX")
cleanup() {
	[ -n "${DBPID:-}" ] && kill -9 "$DBPID" 2>/dev/null
	[ -f "$W/ngx/run/nginx.pid" ] && kill "$(cat "$W/ngx/run/nginx.pid")" 2>/dev/null
	chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"
}
trap cleanup EXIT
R=$W/root
if [ -d "$ROOT" ]; then
	cp -a "$ROOT" "$R" 2>/dev/null || die "can't copy $ROOT"
else
	unsquashfs -q -n -d "$R" "$ROOT" > /dev/null 2>&1 || die "can't unpack $ROOT"
fi
chmod -R u+rwX "$R"
pass=0 failed=0
check() {	# NAME CONDITION
	if eval "$2"; then pass=$((pass + 1)); echo "  ok   $1"
	else failed=$((failed + 1)); echo "  FAIL $1"; fi
}
# The image's programs under qemu-user, their files from the image (-L)
run() { "$QEMU" -L "$R" "$@"; }

echo "== nginx (the image's $(run "$R/usr/sbin/nginx" -v 2>&1 | sed 's/.*: //'))"
mkdir -p "$W/ngx/sbin" "$W/ngx/conf"
# nginx's built-in paths (error log, the fastcgi/scgi/uwsgi temp folders
# under /run/nginx, as on the printer) are this machine's, not the image's
# (qemu-user's -L doesn't cover mkdir or new files): an empty /run and
# /var/log of its own (bwrap) with those folders in them
if command -v bwrap > /dev/null; then
	# Not root inside (a user namespace when run as root, e.g. in a
	# container): nginx then keeps its uid instead of dropping its workers
	# to an unprivileged user that can't read the tests' 0700 folders
	NGXRUN="bwrap --dev-bind / / --tmpfs /run --dir /run/nginx --tmpfs /var/log --dir /var/log/nginx"
	[ "$(id -u)" = 0 ] && NGXRUN="$NGXRUN --unshare-user --uid 1000 --gid 1000"
	NGXRUN="$NGXRUN --"
else
	die "needs bwrap (nginx's /run/nginx and /var/log/nginx)"
fi
cat > "$W/ngx/sbin/nginx" <<EOF
#!/bin/sh
exec $NGXRUN "$QEMU" -L "$R" "$R/usr/sbin/nginx" "\$@"
EOF
chmod +x "$W/ngx/sbin/nginx"
cp "$R/etc/nginx/mime.types" "$W/ngx/conf/mime.types" || die "no /etc/nginx/mime.types in the image"
out=$(cd "$KILN" && sh tools/test_webui_nginx.sh "$W/ngx/sbin/nginx" 2>&1); rc=$?
[ -z "$LOGD" ] || printf '%s\n' "$out" > "$LOGD/test_webui_nginx.log"
printf '%s\n' "$out" | grep -E '^(==|  FAIL)' | sed 's/^/    /'
check "Kiln's test_webui_nginx.sh with the image's nginx ($(printf '%s\n' "$out" | grep -c '^  ok') ok)" \
	'[ $rc = 0 ] && ! printf "%s\n" "$out" | grep -q -e "^  FAIL" -e "SKIP"'

# The image's own web interface files
PORT=$((20000 + $$ % 20000))
N=$W/ngx2
mkdir -p "$N/run" "$N/log"
for ui in fluidd mainsail; do
	d=$R/usr/share/$ui
	[ -f "$d/index.html" ] || { echo "  --   $ui: not in the image"; continue; }
	cat > "$N/nginx.conf" <<EOF
worker_processes 1;
pid $N/run/nginx.pid;
error_log $N/log/error.log warn;
events { worker_connections 16; }
http {
    include $W/ngx/conf/mime.types;
    access_log off;
    client_body_temp_path $N/run/body;
    proxy_temp_path $N/run/proxy;
    server {
        listen 127.0.0.1:$PORT;
        root $d;
        index index.html;
        location / { gzip_static on; try_files \$uri \$uri/ /index.html; }
        location /assets/ { gzip_static always; gunzip on; }
    }
}
EOF
	"$W/ngx/sbin/nginx" -p "$N/" -c "$N/nginx.conf" || { echo "  FAIL nginx did not start for $ui"; failed=$((failed + 1)); continue; }
	sleep 1
	check "$ui: index.html served as the image has it" \
		'curl -s --max-time 10 http://127.0.0.1:$PORT/ | cmp -s - "$d/index.html"'
	a=$(cd "$d" && find assets -name '*.js.gz' 2>/dev/null | sort | head -1)
	if [ -n "$a" ]; then
		check "$ui: ${a%.gz} unpacked for a browser without gzip (gunzip)" \
			'curl -s --max-time 10 http://127.0.0.1:$PORT/${a%.gz} | cmp -s - <(gzip -dc "$d/$a")'
		check "$ui: ${a%.gz} as gzip for a browser with gzip (gzip_static)" \
			'curl -s -D - -o /dev/null --max-time 10 -H "Accept-Encoding: gzip" http://127.0.0.1:$PORT/${a%.gz} | tr -d "\r" | grep -qi "^content-encoding: gzip"'
	fi
	kill "$(cat "$N/run/nginx.pid")" 2>/dev/null; sleep 1
done

echo "== dropbear (the image's $(run "$R/usr/sbin/dropbearmulti" dropbear -V 2>&1 | head -1))"
U=$(id -u) G=$(id -g) H=$W/home
mkdir -p "$H/.ssh" && chmod 700 "$H" "$H/.ssh"
# the test user, in the copy's passwd and shadow (key only, no password)
echo "smoke:x:$U:$G:smoke:$H:/bin/sh" >> "$R/etc/passwd"
[ -f "$R/etc/shadow" ] && echo "smoke:*:20000:0:99999:7:::" >> "$R/etc/shadow"
grep -qx /bin/sh "$R/etc/shells" 2>/dev/null || echo /bin/sh >> "$R/etc/shells"
ssh-keygen -q -t ed25519 -N '' -f "$W/key" > /dev/null
cp "$W/key.pub" "$H/.ssh/authorized_keys" && chmod 600 "$H/.ssh/authorized_keys"
run "$R/usr/sbin/dropbearmulti" dropbearkey -t ed25519 -f "$W/hostkey" > /dev/null 2>&1
check "dropbearkey makes an ed25519 host key" '[ -s "$W/hostkey" ]'
SP=$((PORT + 1))
start_db() {
	: > "$W/db.log"
	# qemu itself in the background ($! its pid, not a function's subshell)
	"$QEMU" -L "$R" "$R/usr/sbin/dropbearmulti" dropbear -F -E -s -r "$W/hostkey" -p "127.0.0.1:$SP" -P "$W/db.pid" 2>> "$W/db.log" &
	DBPID=$!
	sleep 2
}
# dropbear under qemu-user doesn't end on SIGTERM: SIGKILL after 3 s
stop_db() {
	[ -n "${DBPID:-}" ] || return 0
	kill "$DBPID" 2>/dev/null
	for _ in 1 2 3; do kill -0 "$DBPID" 2>/dev/null || break; sleep 1; done
	kill -9 "$DBPID" 2>/dev/null; wait "$DBPID" 2>/dev/null; DBPID=
}
SSHO=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o ConnectTimeout=20 -p "$SP")
start_db
ssh -i "$W/key" "${SSHO[@]}" -o PreferredAuthentications=publickey smoke@127.0.0.1 true > /dev/null 2>&1
sleep 1
check "a key login is accepted (Pubkey auth succeeded)" 'grep -q "Pubkey auth succeeded for .smoke." "$W/db.log"'
chmod 620 "$H/.ssh/authorized_keys"
ssh -i "$W/key" "${SSHO[@]}" -o PreferredAuthentications=publickey smoke@127.0.0.1 true > /dev/null 2>&1
sleep 1
check "a group-writable authorized_keys is refused" '[ "$(grep -c "Pubkey auth succeeded" "$W/db.log")" = 1 ]'
chmod 600 "$H/.ssh/authorized_keys"
ssh "${SSHO[@]}" -o PreferredAuthentications=password -o NumberOfPasswordPrompts=0 smoke@127.0.0.1 true > /dev/null 2>&1
check "no password login offered (-s)" '! grep -qi "password auth succeeded" "$W/db.log"'
stop_db
[ -z "$LOGD" ] || cp "$W/db.log" "$LOGD/dropbear.log"
echo "web-ssh-smoke: $pass ok, $failed failed"
[ "$failed" = 0 ]
