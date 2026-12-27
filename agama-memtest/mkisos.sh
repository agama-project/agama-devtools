#!/bin/bash
# Build the test ISOs from the stock Agama Leap ISO using mkmedia (mksusecd).
#
# Produces in $ISO_DIR:
#   agama-memtest-{kiosk,headless}-zram{on,off}.iso         full unattended install
#   agama-memtest-{kiosk,headless}-zram{on,off}-smoke.iso   with SMOKE=1: profile loaded, no install
#
# Each ISO contains overlay/ at the ISO root (autoinst.json + memtest/) and
# extra boot options appended to the default boot entry.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
source ./config.env

[ -f "$SRC_ISO" ] || { echo "SRC_ISO not found: $SRC_ISO (edit config.env)" >&2; exit 1; }
command -v "$MKMEDIA" >/dev/null || { echo "$MKMEDIA not found (zypper in mksusecd)" >&2; exit 1; }
mkdir -p "$ISO_DIR"

# Render the profile for $PRODUCT / $PATTERNS into a copy of overlay/ (needs python3)
overlay="$ISO_DIR/.overlay"
rm -rf "$overlay"; cp -r overlay "$overlay"
python3 -I - "$overlay/autoinst.json" "$PRODUCT" $PATTERNS <<'PY'
import json, sys
path, product, *patterns = sys.argv[1:]
p = json.load(open(path))
p["product"]["id"] = product
p["software"]["patterns"] = patterns
json.dump(p, open(path, "w"), indent=2)
PY
echo "profile: product=$PRODUCT patterns=$PATTERNS"

# - inst.auto: explicit, although the ISO root location is also a predefined default
# - inst.finish=poweroff: QEMU exits when the installation is done
# - console=ttyS0 first, tty0 last (tty0 stays /dev/console, kernel OOM messages also go to serial.log)
COMMON="inst.auto=file:///run/initramfs/live/autoinst.json inst.finish=poweroff live.password=$LIVE_PASSWORD console=ttyS0,115200 console=tty0"

suffix=""
if [ "${SMOKE:-0}" = 1 ]; then
  COMMON="$COMMON inst.install=0"
  suffix="-smoke"
fi

for scenario in kiosk headless; do
  for zram in on off; do
    opts="$COMMON"
    [ "$scenario" = headless ] && opts="$opts systemd.unit=multi-user.target"
    [ "$zram" = off ] && opts="$opts systemd.mask=zramswap.service"
    # extra kernel/boot options for experiments, e.g. EXTRA_BOOT="rootflags=noatime"
    [ -n "${EXTRA_BOOT:-}" ] && opts="$opts $EXTRA_BOOT"
    out="$ISO_DIR/agama-memtest-$scenario-zram$zram$suffix.iso"
    echo ">>> $out"
    echo "    boot options: $opts"
    rm -f "$out"
    "$MKMEDIA" --create "$out" --boot "$opts" "$SRC_ISO" "$overlay"
  done
done

echo
echo "Done. Verify one ISO, e.g.:"
echo "  $MKMEDIA --list-repos $ISO_DIR/agama-memtest-kiosk-zramon$suffix.iso   # optional"
echo "  isoinfo -R -i $ISO_DIR/agama-memtest-kiosk-zramon$suffix.iso -x /boot/grub2/grub.cfg | grep linux"
echo "  isoinfo -R -i $ISO_DIR/agama-memtest-kiosk-zramon$suffix.iso -f | grep -E 'autoinst|memtest'"
