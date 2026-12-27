#!/bin/bash
# One measurement run.
#
#   ./run.sh <kiosk|headless> <on|off> <mem_mib> <run_id>
#
# Env: ISO_VARIANT=smoke uses the *-smoke.iso (no install, use a short TIMEOUT).
#
# Result directory: $RESULTS_DIR/<scenario>-zram<on|off>-<mem>M-r<run_id>/
#   metrics.log  MEMLOG lines from the guest sampler (virtio serial port)
#   serial.log   guest serial console (kernel messages, fallback MEMLOG lines)
#   shots/       periodic screenshots (if socat is installed)
#   meta.json    run parameters, exit status, wall time
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
source ./config.env

[ $# -eq 4 ] || { sed -n 2,13p "$0"; exit 2; }
scenario=$1 zram=$2 mem=$3 run=$4
case $scenario in kiosk|headless) ;; *) echo "bad scenario $scenario" >&2; exit 2;; esac
case $zram in on|off) ;; *) echo "bad zram $zram" >&2; exit 2;; esac

variant=${ISO_VARIANT:+-$ISO_VARIANT}
iso="$ISO_DIR/agama-memtest-$scenario-zram$zram$variant.iso"
[ -f "$iso" ] || { echo "missing $iso, run ./mkisos.sh first" >&2; exit 1; }

out="$RESULTS_DIR/$scenario-zram$zram-${mem}M-r$run$variant"
if [ -f "$out/meta.json" ]; then
  echo "skip: $out already done (remove it to re-run)"
  exit 0
fi
rm -rf "$out"
mkdir -p "$out/shots"

# fresh disk and UEFI vars for every run, deleted afterwards (keep with KEEP_DISK=1)
qemu-img create -q -f qcow2 "$out/disk.qcow2" "$DISK_SIZE"
cp "$OVMF_VARS" "$out/ovmf-vars.bin"

args=(
  -name "agama-memtest-$scenario-$zram-$mem-$run"
  -machine q35,accel=kvm -cpu host -smp "$CPUS" -m "$mem"
  -rtc base=utc
  -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE"
  -drive "if=pflash,format=raw,file=$out/ovmf-vars.bin"
  -drive "if=none,id=hd0,file=$out/disk.qcow2,format=qcow2"
  -device virtio-blk-pci,drive=hd0,bootindex=1
  -drive "if=none,id=cd0,file=$iso,media=cdrom,readonly=on"
  -device ide-cd,drive=cd0,bus=ide.0,bootindex=0
  -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" -device virtio-net-pci,netdev=net0
  # same virtual GPU in both scenarios, VNC to watch (vncviewer localhost:$VNC_DISPLAY)
  -device virtio-vga -display "vnc=127.0.0.1:$VNC_DISPLAY"
  -serial "file:$out/serial.log"
  -device virtio-serial-pci
  -chardev "file,id=memlog,path=$out/metrics.log"
  -device virtserialport,chardev=memlog,name=memlog
  -monitor "unix:$out/monitor.sock,server=on,wait=off"
  -no-reboot
)

echo ">>> $out  (iso=$iso, mem=${mem}MiB, vnc=:$VNC_DISPLAY, ssh=localhost:$SSH_PORT, timeout=${TIMEOUT}s)"
start=$(date +%s)
started_at=$(date -Is)

timeout -k 30 "$TIMEOUT" "$QEMU" "${args[@]}" &
qpid=$!

spid=""
if [ "$SHOT_INTERVAL" -gt 0 ] && command -v socat >/dev/null; then
  out_abs=$(readlink -f "$out")
  fmt_arg=""
  [ "$SHOT_FORMAT" = png ] && fmt_arg=" -f png"
  (
    sleep 20
    while kill -0 "$qpid" 2>/dev/null; do
      echo "screendump $out_abs/shots/$(printf %05d $(( $(date +%s) - start ))).$SHOT_FORMAT$fmt_arg" |
        socat - "UNIX-CONNECT:$out/monitor.sock" >/dev/null 2>&1 || true
      sleep "$SHOT_INTERVAL"
    done
  ) &
  spid=$!
fi

rc=0
wait "$qpid" || rc=$?
[ -n "$spid" ] && kill "$spid" 2>/dev/null || true
end=$(date +%s)

timed_out=false
[ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] && timed_out=true
done_marker=false
grep -q '"event":"done"' "$out/metrics.log" "$out/serial.log" 2>/dev/null && done_marker=true

cat > "$out/meta.json" <<EOF
{
  "scenario": "$scenario",
  "zram": "$zram",
  "mem_mib": $mem,
  "run": "$run",
  "variant": "${ISO_VARIANT:-}",
  "iso": "$iso",
  "src_iso": "$SRC_ISO",
  "product": "$PRODUCT",
  "patterns": "$PATTERNS",
  "tag": "$TAG",
  "cpus": $CPUS,
  "disk": "$DISK_SIZE",
  "started_at": "$started_at",
  "wall_s": $(( end - start )),
  "qemu_rc": $rc,
  "timed_out": $timed_out,
  "done_marker": $done_marker,
  "host": "$(uname -r)"
}
EOF

[ "${KEEP_DISK:-0}" = 1 ] || rm -f "$out/disk.qcow2"
rm -f "$out/monitor.sock"
echo "<<< $out: rc=$rc timed_out=$timed_out done=$done_marker wall=$(( end - start ))s"
