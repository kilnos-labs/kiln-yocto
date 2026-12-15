#!/bin/bash
# QEMU check of the Yocto Neptune 4 Max image: the parts of Kiln's
# buildroot/board/neptune4max/test/qemu-image-test.sh that apply without
# U-Boot (boot 1, slot A). The disk has the eMMC image's partitions
# (image/assemble.sh: p1 FAT boot, p2 recovery, p3/p4 512 MiB slots, p5 data)
# and the kernel is started the way boot.cmd starts it (root=, init=
# /sbin/neptune-preinit, neptune.slot=a).
# Runs inside the kas container (scripts/tower-build.sh shell kas/neptune4max.yml
# -c "bash /repo/scripts/qemu-n4m-test.sh"); needs `bitbake build-sysroots`
# with qemu-system-native, dosfstools-native, mtools-native, e2fsprogs-native,
# util-linux-native built.
set -uo pipefail
T=/scratch/tmp/kiln
D=$T/deploy/images/neptune4max
N=$T/sysroots/x86_64
export PATH=$N/usr/bin:$N/usr/sbin:$N/bin:$N/sbin:$PATH
W=/scratch/work/qemu-n4m-test
PORT=${PORT:-2233}
PASS=0 FAIL=0 QPID=
ok() { echo "PASS: $*"; PASS=$((PASS + 1)); }
bad() { echo "FAIL: $*"; FAIL=$((FAIL + 1)); }
check() { local d=$1; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }
cleanup() { [ -n "$QPID" ] && kill "$QPID" 2>/dev/null; }
trap cleanup EXIT
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
SSH=(ssh -p "$PORT" -i "$W/key" -o BatchMode=yes -o StrictHostKeyChecking=no
	-o UserKnownHostsFile="$W/known_hosts" -o LogLevel=ERROR -o ConnectTimeout=5 root@127.0.0.1)
r() { "${SSH[@]}" "$@" 2>/dev/null; }
wait_ssh() { local i=0; while [ $i -lt 400 ]; do r true && return 0; sleep 3; i=$((i + 3)); done; return 1; }
wait_log() { local i=0; while [ $i -lt "$2" ]; do grep -aq "$1" serial.log && return 0; sleep 1; i=$((i + 1)); done; return 1; }

SQ=$(ls -t "$D"/kiln-image-neptune4max-neptune4max*.squashfs-zst | head -n1)
echo "=== image: $SQ ($(stat -L -c %s "$SQ") bytes)"
ssh-keygen -q -t ed25519 -N '' -f key
cp key.pub authorized_keys
printf 'BOARD=qemu\nEXTRA_BOOTARGS=console=ttyAMA0 neptune.emmc=/dev/vda\nKLIPPY_CPU=3\nBOOTLIMIT=3\nHOSTNAME=neptune-qemu\n' > neptune.conf

# Partitions as image/assemble.sh (sizes; GPT; fixed PARTUUIDs)
mkfs.vfat -C -n NEPTUNE -i 4e505431 boot.vfat $((64 * 1024)) >/dev/null
mmd -i boot.vfat ::/neptune
mcopy -i boot.vfat neptune.conf authorized_keys ::/neptune/
mkfs.vfat -C -n RECOVERY rec.vfat $((128 * 1024)) >/dev/null
truncate -s 256M data.ext4 && mkfs.ext4 -q -L data data.ext4
truncate -s 2G emmc.img
sfdisk -q emmc.img <<EOF
label: gpt
start=32768, size=64MiB, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, uuid=6e657074-756e-4f53-8000-000000000001, name=boot
size=128MiB, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, uuid=6e657074-756e-4f53-8000-000000000002, name=recovery
size=512MiB, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=6e657074-756e-4f53-8000-000000000003, name=system_a
size=512MiB, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=6e657074-756e-4f53-8000-000000000004, name=system_b
size=256MiB, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=6e657074-756e-4f53-8000-000000000005, name=data
EOF
put() { local s; s=$(sfdisk -d emmc.img | awk -v n="emmc.img$1 " 'index($0, n) == 1 { sub(/.*start= */, ""); sub(/,.*/, ""); print }'); dd if="$2" of=emmc.img bs=512 seek="$s" conv=notrunc status=none; }
put 1 boot.vfat; put 2 rec.vfat; put 3 "$SQ"; put 5 data.ext4
# The real image is smaller than the disk: the preinit moves the GPT's
# backup copy and grows p5
truncate -s 1300M emmc.img; truncate -s 2G emmc.img
sfdisk -d emmc.img | grep '^emmc'

echo "=== boot 1: slot A"
start=$(date +%s)
setsid qemu-system-aarch64 -M virt -cpu cortex-a53 -smp 4 -m 1024 -kernel "$D/Image" \
	-append "console=ttyAMA0 root=PARTUUID=6e657074-756e-4f53-8000-000000000003 rootfstype=squashfs ro rootwait init=/sbin/neptune-preinit panic=10 net.ifnames=0 neptune.slot=a isolcpus=3 neptune.emmc=/dev/vda" \
	-drive if=none,file=emmc.img,format=raw,id=d -device virtio-blk-device,drive=d \
	-netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$PORT-:22" -device virtio-net-device,netdev=n0 \
	-display none -monitor none -serial "${SERIAL:-file:serial.log}" &
QPID=$!
if [ -n "${CONSOLE_CMDS:-}" ]; then	# debug: log in on the console and run commands
	sleep 1
	eval "python3 /repo/scripts/qemu-console.py $W/console.sock serial.log $CONSOLE_CMDS"
	[ -n "${SSH_DEBUG:-}" ] && "${SSH[@]/-o LogLevel=ERROR/-v}" -v true 2>&1 | tail -25
	cp serial.log /scratch/work/qemu-n4m-serial.log; exit 0
fi
check "kernel started the preinit" wait_log "neptune: " 240
check "ssh with the key from neptune/authorized_keys" wait_ssh
echo "ssh up after $(( $(date +%s) - start )) s"
if [ -n "${DEBUG_CMDS:-}" ]; then	# debug: commands over ssh, then stop
	sleep "${DEBUG_WAIT:-60}"; r "$DEBUG_CMDS"; exit 0
fi
r 'cat /etc/kiln-version; cat /proc/cmdline; mount | grep -E " / | /data "; cat /usr/lib/os-release'
check "root is squashfs" bash -c "${SSH[*]} 'mount' 2>/dev/null | grep -q ' / type squashfs'"
check "/data is ext4" bash -c "${SSH[*]} 'mount' 2>/dev/null | grep -q ' /data type ext4'"
check "Kiln OS image (VERSION_CODENAME Neptune4Max)" bash -c "${SSH[*]} cat /usr/lib/os-release 2>/dev/null | grep -q 'VERSION_CODENAME=\"Neptune4Max\"'"
check "PREEMPT_RT kernel" bash -c "${SSH[*]} uname -v 2>/dev/null | grep -q PREEMPT_RT"
check "klipper is uid 1000" test "$(r 'id -u klipper')" = 1000
check "printer_data owned by klipper, uid 1000" test "$(r "ls -ldn /data/printer_data | awk '{print \$3}'")" = 1000
check "SSH refuses passwords (dropbear -s -g)" bash -c "${SSH[*]} 'cat /proc/\$(pidof dropbear | cut -d\" \" -f1)/cmdline' 2>/dev/null | tr '\\0' ' ' | grep -q -- '-s -g'"
check "data partition grown to the end of the 2 GiB disk (> 700 MiB)" test "$(r "df -k /data | awk 'NR==2{print \$2}'")" -gt 700000
check "GPT whole after the grow" bash -c "${SSH[*]} 'sfdisk --verify \$(cat /run/neptune/emmc)' 2>&1 | grep -q 'No errors detected'"
check "hostname from neptune.conf" test "$(r hostname)" = neptune-qemu
check "klippy CPU file" test "$(r cat /run/neptune/klippy-cpu)" = 3
check "klippy started without klipper.enable (klipper-on)" bash -c "${SSH[*]} 'i=0; while [ \$i -lt 180 ]; do kill -0 \$(cat /var/run/klipper.pid) 2>/dev/null && exit 0; sleep 2; i=\$((i+2)); done; exit 1' 2>/dev/null"
check "klippy pinned to CPU 3" bash -c "${SSH[*]} 'taskset -p \$(cat /var/run/klipper.pid)' 2>/dev/null | grep -q 'mask: 8\$'"
check "the console says which printer the image is for" wait_log "kiln: Kiln OS for the Elegoo Neptune 4 Max" 120
check "Kiln's core kiln.cfg in the image" r 'grep -q "^\[kiln_plugins\]" /usr/share/kiln/klipper/kiln.cfg'
check "the first-boot printer.cfg includes kiln.cfg" r 'grep -qx "\[include /usr/share/kiln/klipper/kiln.cfg\]" /data/printer_data/config/printer.cfg'
check "klippy read [kiln_plugins] (klippy.log config dump)" bash -c "${SSH[*]} 'i=0; while [ \$i -lt 180 ]; do grep -q \"^\\[kiln_plugins\\]\" /data/printer_data/logs/klippy.log && exit 0; sleep 2; i=\$((i+2)); done; exit 1' 2>/dev/null"
check "Moonraker answers (port 7125, klippy_state)" bash -c "${SSH[*]} 'i=0; while [ \$i -lt 240 ]; do wget -T 10 -q -O - http://127.0.0.1:7125/server/info 2>/dev/null | grep -q klippy_state && exit 0; sleep 3; i=\$((i+3)); done; exit 1' 2>/dev/null"
check "kiln_os component answers" bash -c "${SSH[*]} 'wget -T 10 -q -O - http://127.0.0.1:7125/machine/kiln_os/info' 2>/dev/null | grep -q '\"device\"'"
r 'wget -T 10 -q -O - http://127.0.0.1:7125/server/info; echo; tail -n 5 /data/printer_data/logs/moonraker.log; ps w | grep -E "python|dropbear" | grep -v grep'
r 'df -h / /data; free -m'
echo "=== $PASS passed, $FAIL failed"
cp serial.log /scratch/work/qemu-n4m-serial.log
[ "$FAIL" = 0 ]
