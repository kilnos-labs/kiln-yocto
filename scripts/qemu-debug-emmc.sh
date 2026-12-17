#!/bin/bash
# Boot the assembled eMMC image (neptune4max-out) under QEMU as Kiln's
# qemu-image-test.sh does (its U-Boot, its neptune.conf without Wi-Fi) and
# run DEBUG_CMDS over SSH once it answers. For looking into a failed check.
set -u
T=/scratch/tmp/kiln
N=$T/sysroots/x86_64
export PATH=$N/usr/bin:$N/usr/sbin:$N/bin:$N/sbin:$PATH
OUT=$T/deploy/images/neptune4max/neptune4max-out
W=/scratch/work/qemu-debug
rm -rf $W && mkdir -p $W && cd $W
zstd -dc $OUT/neptune4max-emmc.img.zst > emmc.img && truncate -s 2G emmc.img
ssh-keygen -q -t ed25519 -N '' -f key && cp key.pub authorized_keys
printf 'BOARD=qemu\nEXTRA_BOOTARGS=console=ttyAMA0 neptune.emmc=/dev/vda\nKLIPPY_CPU=3\nHOSTNAME=neptune-qemu\n' > neptune.conf
mcopy -o -i emmc.img@@16M authorized_keys neptune.conf ::/neptune/
qemu-system-aarch64 -M virt -cpu cortex-a53 -smp 4 -m 1024 -bios $OUT/bootloader/test/u-boot-qemu.bin \
	-drive if=none,file=emmc.img,format=raw,id=d -device virtio-blk-device,drive=d \
	-netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device virtio-net-device,netdev=n0 \
	-display none -monitor none -serial file:serial.log &
Q=$!
SSH="ssh -p 2224 -i key -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 root@127.0.0.1"
i=0; until $SSH true 2>/dev/null; do sleep 3; i=$((i+3)); [ $i -lt 300 ] || { tail -30 serial.log; kill $Q; exit 1; }; done
echo "ssh after $i s"
# The commands: /scratch/work/debug-cmds.sh (the environment doesn't reach
# the container), first line may be "# wait N"
C=/scratch/work/debug-cmds.sh
w=$(sed -n '1s/^# wait \([0-9]*\)$/\1/p' $C 2>/dev/null)
sleep ${w:-60}
[ -f $C ] && $SSH sh < $C
# A second batch after a reboot the first one started (e.g. neptune-bootstate
# try b; reboot): /scratch/work/debug-cmds2.sh, same "# wait N" first line
C2=/scratch/work/debug-cmds2.sh
if [ -f $C2 ]; then
	sleep 10
	i=0; until $SSH true 2>/dev/null; do sleep 3; i=$((i+3)); [ $i -lt 300 ] || { tail -30 serial.log; kill $Q; exit 1; }; done
	echo "ssh again after $i s"
	w=$(sed -n '1s/^# wait \([0-9]*\)$/\1/p' $C2)
	sleep ${w:-60}
	$SSH sh < $C2
fi
kill $Q
