#!/bin/bash
# Memory sampler, runs inside the Agama live system.
# Started by the "memtest-start" pre script (see autoinst.json) as a transient
# systemd unit. Writes one "MEMLOG {json}" line per interval to the virtio
# serial port (host file metrics.log), or to ttyS0 as a fallback.
#
# Deliberately cheap: one df + one awk process per sample, no python/jq.

shopt -s nullglob

DIR=$(dirname "$(readlink -f "$0")")
INTERVAL=${MEMTEST_INTERVAL:-2}
PORT=/dev/virtio-ports/memlog
[ -w "$PORT" ] || PORT=/dev/ttyS0
# virtio ports are exclusive-open: this process is the ONLY writer. Other
# scripts (done.sh) queue lines in $EVENTS and the loop below forwards them.
EVENTS=/run/memtest/events
mkdir -p /run/memtest
for _ in $(seq 1 30); do
  { exec 3>>"$PORT"; } 2>/dev/null && break
  sleep 1
done
if ! { : >&3; } 2>/dev/null; then
  echo "memsampler: cannot open $PORT" >&2
  exit 1
fi

json_escape() { sed -e 's/["\\]/_/g' | tr -d '\n'; }

# one-time info: cmdline, active target, zram devices
cmdline=$(json_escape < /proc/cmdline)
graphical=$(systemctl is-active graphical.target 2>/dev/null)
zram_devs=$(ls -d /sys/block/zram* 2>/dev/null | wc -l)
zram_active=$(systemctl is-active zramswap.service 2>/dev/null)
# one-time facts for comparing images/products
osname=$(. /etc/os-release 2>/dev/null; printf '%s' "$PRETTY_NAME" | json_escape)
kernel=$(uname -r | json_escape)
pkgs=$(rpm -q --qf '%{NAME}=%{VERSION}-%{RELEASE},' agama firefox gnome-kiosk mutter zypper libzypp 2>/dev/null | sed 's/package [^,]* is not installed,//g' | json_escape)
swappiness=$(cat /proc/sys/vm/swappiness 2>/dev/null)
zram_size=$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)
# every tmpfs/ramfs mount with its used bytes: shows what the "Shmem" in /proc/meminfo is
tmpfs=$(df -B1 --output=target,used -t tmpfs -t ramfs 2>/dev/null |
        awk 'NR>1 { gsub(/["\\]/, "_", $1); printf "%s\"%s\":%s", (n++ ? "," : ""), $1, $2 }')
dmtable=$(dmsetup table live-rw 2>/dev/null | json_escape)
loops=$(losetup -a 2>/dev/null | json_escape)
mounts=$(grep -E ' (overlay|ramfs|rootfs) |initramfs|overlayfs' /proc/mounts | json_escape)
printf 'MEMLOG-EVENT {"event":"sampler-start","t":%s,"cmdline":"%s","graphical":"%s","zram_devices":%s,"zramswap":"%s","port":"%s","os":"%s","kernel":"%s","pkgs":"%s","swappiness":%s,"zram_disksize":%s,"tmpfs":{%s},"dm_live_rw":"%s","loops":"%s","mounts":"%s"}\n' \
  "$(cut -d' ' -f1 /proc/uptime)" "$cmdline" "$graphical" "$zram_devs" "$zram_active" "$PORT" \
  "$osname" "$kernel" "$pkgs" "${swappiness:-0}" "${zram_size:-0}" "$tmpfs" "$dmtable" "$loops" "$mounts" >&3

while :; do
  phase=$(cat /run/memtest/phase 2>/dev/null || echo unknown)
  dfv=$(df -B1 --output=target,used / /run /tmp /dev/shm 2>/dev/null |
        awk 'NR>1 { printf "%s\"%s\":%s", (n++ ? "," : ""), $1, $2 }')
  # live root = dm snapshot "live-rw": its copy-on-write usage is RAM when the
  # COW store lives on tmpfs (shows up as Shmem); status: "<start> <len> snapshot <used>/<total> <meta>" in 512 B sectors
  cow=$(dmsetup status live-rw 2>/dev/null | awk '$3 == "snapshot" { split($4, a, "/"); printf "%d", a[1] * 512 }')
  [ -n "$cow" ] && dfv="$dfv${dfv:+,}\"cow_live_rw\":$cow"
  memfds=$(ls -l /proc/[0-9]*/fd 2>/dev/null | grep -c memfd)
  dfv="$dfv${dfv:+,}\"memfd_fds\":$memfds"
  awk -v phase="$phase" -v dfv="$dfv" -f "$DIR/sample.awk" \
    /proc/uptime /proc/meminfo /proc/pressure/memory /proc/vmstat \
    /sys/block/zram*/mm_stat \
    /proc/[0-9]*/comm /proc/[0-9]*/smaps_rollup 2>/dev/null >&3
  # forward queued events from other scripts
  if [ -s "$EVENTS" ]; then
    mv "$EVENTS" "$EVENTS.fwd" && cat "$EVENTS.fwd" >&3 && rm -f "$EVENTS.fwd"
  fi
  sleep "$INTERVAL"
done
