#!/bin/bash
# Run by the "memtest-done" post script (chroot: false) at the end of the
# installation, before Agama powers the machine off (inst.finish=poweroff).
# Reports OOM kills, failed units, restarts, Firefox crashes, then a "done" marker.
#
# The virtio port is exclusive-open and held by memsampler, so this script must
# NOT open it. It appends lines to $EVENTS and the sampler forwards them.

mkdir -p /run/memtest
EVENTS=/run/memtest/events

esc() { sed -e 's/["\\]/_/g' | tr -d '\r'; }
now() { cut -d' ' -f1 /proc/uptime; }
emit() { printf 'MEMLOG-EVENT %s\n' "$1" >> "$EVENTS"; }

echo post > /run/memtest/phase

journalctl -k -b --no-pager -o short-monotonic 2>/dev/null |
  grep -E -i 'out of memory|oom-kill|killed process' | esc |
  while IFS= read -r l; do emit "{\"event\":\"oom\",\"t\":$(now),\"line\":\"$l\"}"; done

systemctl --failed --no-legend --plain 2>/dev/null | esc |
  while IFS= read -r l; do emit "{\"event\":\"failed-unit\",\"t\":$(now),\"line\":\"$l\"}"; done

# services that were restarted (e.g. crashed and auto-restarted)
for u in agama-web-server.service agama.service display-manager.service; do
  n=$(systemctl show -p NRestarts --value "$u" 2>/dev/null)
  [ -n "$n" ] && emit "{\"event\":\"restarts\",\"t\":$(now),\"unit\":\"$u\",\"n\":$n}"
done

# firefox crash reports (kiosk)
crashes=$(find /root/.mozilla -path '*Crash Reports/pending/*.dmp' 2>/dev/null | wc -l)
emit "{\"event\":\"firefox-crashes\",\"t\":$(now),\"n\":$crashes}"

# let the sampler write a final "post" sample, then the done marker
sleep 4
emit "{\"event\":\"done\",\"t\":$(now)}"

# wait (max 20 s) until the sampler has forwarded everything
if systemctl -q is-active memsampler.service; then
  for _ in $(seq 1 10); do
    [ -s "$EVENTS" ] || [ -e "$EVENTS.fwd" ] || break
    sleep 2
  done
else
  # sampler is not running: nobody holds the port, write directly
  PORT=/dev/virtio-ports/memlog
  [ -w "$PORT" ] || PORT=/dev/ttyS0
  cat "$EVENTS" >> "$PORT"
fi
exit 0
