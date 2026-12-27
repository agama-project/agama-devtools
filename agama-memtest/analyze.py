#!/usr/bin/env python3
"""Summarise agama-memtest results.

    ./analyze.py [results_dir] [--plots] [--include-smoke]

Writes <results_dir>/summary.csv (one row per run) and <results_dir>/report.md
(per-configuration verdicts and the resulting minimum/recommended memory).
With --plots (needs matplotlib) also <run>/timeline.png and peaks.png.
Only the Python standard library is required otherwise.
"""

import argparse
import csv
import json
import re
import statistics
from collections import defaultdict
from pathlib import Path

# ---- pass criteria (see README.md) -----------------------------------------
# Memory-stall rating of a configuration = median over its runs of the share of
# the install during which at least one task was stalled on memory (PSI "some").
STALL_OK_PCT = 5.0     # <= this: OK (counts as pass)
STALL_POOR_PCT = 15.0  # >  this: POOR; in between: DEGRADED (installs, but slow/laggy)
# Informational only (columns in summary.csv, no effect on the verdict):
PSI_SOME_LIMIT = 10.0  # % (avg10) ...
PSI_SPIKE_MAX_S = 30  # ... may be exceeded for at most this long in one go
PSI_FULL_LIMIT = 5.0  # % (avg10) ... may be exceeded for at most PSI_SPIKE_MAX_S in one go
TIME_FACTOR = None  # e.g. 1.15: fail if wall time > baseline median * factor. Off by default:
#                      online installs vary +-40% with mirror/cache state (see README)
BASELINE_MIB = 8192  # runs >= this with zram off form the baseline
PAGE_KIB = 4

# process name (comm, max 15 chars) -> group
GROUPS = [
    ("firefox", r"^(firefox.*|Isolated Web Co|Isolated Servic|Web Content|WebExtensions|"
                r"Privileged Cont|RDD Process|Socket Process|Utility Process|GPU Process|"
                r"Forked Child|glxtest|vaapitest|Web Content)$"),
    ("desktop", r"^(gnome-.*|gsd-.*|Xwayland|gdm.*|mutter.*|at-spi.*|pipewire.*|wireplumber|"
                r"orca|brltty|ibus.*|dconf.*|xdg-.*|gvfs.*|goa-.*|evolution.*|tracker.*)$"),
    ("agama", r"^agama"),
    ("ruby", r"^ruby"),
    ("zypp/rpm", r"^(rpm.*|zypp.*|zypper|.*\.rpm|scriptlet.*|dracut.*|mkinitrd|kernel-install)$"),
    ("systemd", r"^(systemd.*|\(sd-.*|udevadm|journal.*)$"),
    ("network", r"^(NetworkManager|nm-.*|wickedd.*|avahi.*|sshd.*)$"),
]
GROUPS = [(n, re.compile(r)) for n, r in GROUPS]


def group_of(comm):
    for name, rx in GROUPS:
        if rx.match(comm):
            return name
    return "other"


def mib(kib):
    return kib / 1024.0


def load_run(d):
    meta_p = d / "meta.json"
    if not meta_p.exists():
        return None
    meta = json.loads(meta_p.read_text())
    samples, events = [], []
    for name in ("metrics.log", "serial.log"):
        p = d / name
        if not p.exists():
            continue
        s, e = [], []
        for line in p.read_text(errors="replace").splitlines():
            i = line.find("MEMLOG")
            if i < 0:
                continue
            line = line[i:]
            try:
                if line.startswith("MEMLOG-EVENT "):
                    e.append(json.loads(line[len("MEMLOG-EVENT "):]))
                elif line.startswith("MEMLOG "):
                    s.append(json.loads(line[len("MEMLOG "):]))
            except json.JSONDecodeError:
                pass  # truncated line (e.g. at poweroff)
        if s or e:
            samples, events = s, e
            if s:
                break
    return meta, samples, events


def used_kib(s):
    m = s["mem"]
    return m.get("MemTotal", 0) - m.get("MemAvailable", 0)


def swap_kib(s):
    m = s["mem"]
    return m.get("SwapTotal", 0) - m.get("SwapFree", 0)


def longest_above(samples, key, limit):
    longest = cur = 0.0
    prev_t = None
    for s in samples:
        t = float(s["t"])
        v = float(s["psi"].get(key, 0))
        if v >= limit and prev_t is not None:
            cur += t - prev_t
            longest = max(longest, cur)
        elif v < limit:
            cur = 0.0
        prev_t = t
    return longest


def delta(samples, section, key):
    vals = [s[section].get(key) for s in samples if s[section].get(key) is not None]
    return (vals[-1] - vals[0]) if len(vals) >= 2 else 0


def groups_at(s):
    g = defaultdict(int)
    for comm, v in s.get("procs", {}).items():
        g[group_of(comm)] += v[0]
    return dict(g)


def split_at(s):
    """(anon, file, shmem) PSS in kB of all processes, or None for old logs."""
    if "pss_anon" not in s:
        return None
    return s["pss_anon"], s["pss_file"], s["pss_shmem"]


def top_procs(s, n=8):
    """Top process names by PSS with the anon/file/shmem split (new logs only)."""
    out = []
    for comm, v in sorted(s.get("procs", {}).items(), key=lambda kv: -kv[1][0])[:n]:
        if len(v) >= 6:
            out.append(f"{comm}={round(mib(v[0]))} (anon {round(mib(v[3]))}/file {round(mib(v[4]))}/shm {round(mib(v[5]))})")
        else:
            out.append(f"{comm}={round(mib(v[0]))}")
    return ", ".join(out)


def check_cmdline(meta, start_ev):
    if not start_ev:
        return "no sampler-start event"
    cmd = start_ev.get("cmdline", "")
    problems = []
    headless = "systemd.unit=multi-user.target" in cmd
    if (meta["scenario"] == "headless") != headless:
        problems.append("systemd.unit mismatch")
    masked = "systemd.mask=zramswap.service" in cmd
    if (meta["zram"] == "off") != masked:
        problems.append("zram mask mismatch")
    if meta["scenario"] == "kiosk" and start_ev.get("graphical") != "active":
        problems.append(f"graphical.target={start_ev.get('graphical')}")
    # zramswap.service is a oneshot: its state is "activating"/"inactive" even
    # when zram is on, so it is only reliable as "not active" for the masked case.
    # An idle /sys/block/zram0 also exists when masked (module loaded).
    if meta["zram"] == "off" and start_ev.get("zramswap") == "active":
        problems.append("zramswap.service active")
    return "; ".join(problems) or "ok"


def analyse(d):
    loaded = load_run(d)
    if loaded is None:
        return None
    meta, samples, events = loaded
    r = {
        "dir": d.name,
        "scenario": meta["scenario"],
        "zram": meta["zram"],
        "mem_mib": meta["mem_mib"],
        "run": meta["run"],
        "variant": meta.get("variant", ""),
        "wall_s": meta["wall_s"],
        "timed_out": meta["timed_out"],
        "samples": len(samples),
    }
    ev = defaultdict(list)
    for e in events:
        ev[e.get("event")].append(e)
    r["done"] = bool(ev["done"]) or meta.get("done_marker", False)
    r["oom_events"] = len(ev["oom"])
    r["failed_units"] = "; ".join(e["line"] for e in ev["failed-unit"])
    r["restarts"] = sum(int(e.get("n", 0)) for e in ev["restarts"])
    r["firefox_crashes"] = sum(int(e.get("n", 0)) for e in ev["firefox-crashes"])
    # boot-time facts from the serial console (also explains runs that never boot)
    ser = d / "serial.log"
    if ser.exists():
        txt = ser.read_text(errors="replace")
        m = re.search(r"Memory: (\d+)K/(\d+)K available \((.*?)\)", txt)
        if m:
            r["boot_mem_avail_mib"] = round(int(m.group(1)) / 1024)
            rs = re.search(r"(\d+)K reserved", m.group(3))
            r["boot_reserved_mib"] = round(int(rs.group(1)) / 1024) if rs else ""
        m = re.search(r"Freeing initrd memory: (\d+)K", txt)
        if m:
            r["initrd_mib"] = round(int(m.group(1)) / 1024)
        if "Kernel panic" in txt:
            why = "initramfs unpacking failed (initrd does not fit in RAM)" if "Initramfs unpacking failed" in txt else "see serial.log"
            r["boot_failure"] = "kernel panic at boot: " + why
    r["cmdline_check"] = check_cmdline(meta, ev["sampler-start"][0] if ev["sampler-start"] else None)

    if samples:
        peak = max(samples, key=used_kib)
        r["memtotal_mib"] = round(mib(samples[0]["mem"].get("MemTotal", 0)))
        r["peak_used_mib"] = round(mib(used_kib(peak)))
        # used + swapped out: the real working set when the system is swapping
        r["peak_footprint_mib"] = round(mib(max(used_kib(x) + swap_kib(x) for x in samples)))
        r["peak_phase"] = peak.get("phase", "")
        r["peak_t"] = peak["t"]
        r["min_avail_mib"] = round(mib(min(s["mem"].get("MemAvailable", 0) for s in samples)))
        r["peak_shmem_mib"] = round(mib(max(s["mem"].get("Shmem", 0) for s in samples)))
        cows = [s["df"].get("cow_live_rw") for s in samples if s.get("df", {}).get("cow_live_rw") is not None]
        if cows:
            r["cow_live_rw_start_mib"] = round(cows[0] / 2**20)
            r["cow_live_rw_peak_mib"] = round(max(cows) / 2**20)
        r["peak_shmem_start_mib"] = round(mib(samples[0]["mem"].get("Shmem", 0)))
        r["peak_swap_mib"] = round(mib(max(swap_kib(s) for s in samples)))
        r["peak_zram_orig_mib"] = round(max(s["zram"]["orig"] for s in samples) / 2**20)
        r["peak_zram_mem_mib"] = round(max(s["zram"]["used"] for s in samples) / 2**20)
        r["swapin_mib"] = round(delta(samples, "vm", "pswpin") * PAGE_KIB / 1024)
        r["swapout_mib"] = round(delta(samples, "vm", "pswpout") * PAGE_KIB / 1024)
        r["oom_kills"] = delta(samples, "vm", "oom_kill")
        span = float(samples[-1]["t"]) - float(samples[0]["t"])
        r["sampled_s"] = round(span)
        stall_us = delta(samples, "psi", "some_total")
        r["psi_some_share_pct"] = round(100.0 * stall_us / 1e6 / span, 2) if span > 0 else 0
        r["psi_some_max"] = max(float(s["psi"].get("some_avg10", 0)) for s in samples)
        r["psi_full_max"] = max(float(s["psi"].get("full_avg10", 0)) for s in samples)
        r["psi_some_longest_s"] = round(longest_above(samples, "some_avg10", PSI_SOME_LIMIT))
        r["psi_full_longest_s"] = round(longest_above(samples, "full_avg10", PSI_FULL_LIMIT))
        full_us = delta(samples, "psi", "full_total")
        r["psi_full_share_pct"] = round(100.0 * full_us / 1e6 / span, 2) if span > 0 else 0
        by_phase = defaultdict(int)
        for s in samples:
            by_phase[s.get("phase", "")] = max(by_phase[s.get("phase", "")], used_kib(s))
        r["peak_by_phase_mib"] = " ".join(f"{p}={round(mib(v))}" for p, v in by_phase.items())
        sp = split_at(peak)
        if sp:
            r["peak_pss_anon_mib"], r["peak_pss_file_mib"], r["peak_pss_shmem_mib"] = (round(mib(x)) for x in sp)
        r["top_procs_at_peak"] = top_procs(peak)
        g = groups_at(peak)
        r["groups_at_peak_mib"] = " ".join(
            f"{k}={round(mib(v))}" for k, v in sorted(g.items(), key=lambda kv: -kv[1]))
    r["_samples"] = samples
    return r


def verdict(r, baseline_s):
    reasons = []
    if not r["done"]:
        reasons.append("not finished" + (" (timeout)" if r["timed_out"] else ""))
    if r.get("oom_kills", 0) or r["oom_events"]:
        reasons.append("OOM")
    if r["restarts"]:
        reasons.append("service restart")
    if r["firefox_crashes"]:
        reasons.append("firefox crash")
    if TIME_FACTOR and baseline_s and r["done"] and r["wall_s"] > baseline_s * TIME_FACTOR:
        reasons.append(f"slow {r['wall_s'] / baseline_s:.2f}x")
    if r.get("boot_failure"):
        reasons.append(r["boot_failure"])
    elif r["cmdline_check"] != "ok":
        reasons.append("cmdline: " + r["cmdline_check"])
    return ("PASS" if not reasons else "FAIL"), "; ".join(reasons)


def plots(results, outdir):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib not available, skipping plots")
        return
    for r in results:
        s = r["_samples"]
        if not s:
            continue
        t = [(float(x["t"]) - float(s[0]["t"])) / 60 for x in s]
        fig, (a1, a2) = plt.subplots(2, 1, figsize=(11, 7), sharex=True)
        a1.plot(t, [mib(used_kib(x)) for x in s], label="used (MemTotal-MemAvailable)")
        a1.plot(t, [mib(x["mem"].get("Shmem", 0)) for x in s], label="Shmem (tmpfs/overlay)")
        a1.plot(t, [mib(swap_kib(x)) for x in s], label="swap used")
        a1.plot(t, [x["zram"]["used"] / 2**20 for x in s], label="zram RAM used")
        a1.axhline(mib(s[0]["mem"].get("MemTotal", 0)), color="grey", ls=":", label="MemTotal")
        a1.set_ylabel("MiB")
        a1.legend(fontsize=8)
        a1.set_title(r["dir"])
        a2.plot(t, [float(x["psi"].get("some_avg10", 0)) for x in s], label="PSI some avg10")
        a2.plot(t, [float(x["psi"].get("full_avg10", 0)) for x in s], label="PSI full avg10")
        a2.set_ylabel("%")
        a2.set_xlabel("minutes since sampler start")
        a2.legend(fontsize=8)
        prev = None
        for ti, x in zip(t, s):
            if x.get("phase") != prev:
                for a in (a1, a2):
                    a.axvline(ti, color="k", lw=0.5)
                a1.text(ti, a1.get_ylim()[1] * 0.95, x.get("phase", ""), fontsize=7)
                prev = x.get("phase")
        fig.tight_layout()
        fig.savefig(outdir / r["dir"] / "timeline.png", dpi=90)
        plt.close(fig)

    fig, ax = plt.subplots(figsize=(8, 5))
    series = defaultdict(list)
    for r in results:
        if "peak_used_mib" in r:
            series[(r["scenario"], r["zram"])].append((r["mem_mib"], r["peak_used_mib"]))
    for (sc, z), pts in sorted(series.items()):
        pts.sort()
        ax.plot([p[0] for p in pts], [p[1] for p in pts], "o-", label=f"{sc} zram {z}")
    ax.set_xlabel("VM memory (MiB)")
    ax.set_ylabel("peak used (MiB)")
    ax.legend()
    fig.tight_layout()
    fig.savefig(outdir / "peaks.png", dpi=90)
    plt.close(fig)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("results", nargs="?", default="results")
    ap.add_argument("--plots", action="store_true")
    ap.add_argument("--include-smoke", action="store_true", help="also list *-smoke runs")
    args = ap.parse_args()
    outdir = Path(args.results)

    results = [r for d in sorted(outdir.iterdir()) if d.is_dir() and (r := analyse(d))]
    if not args.include_smoke:
        results = [r for r in results if not r["variant"]]
    if not results:
        print(f"no finished runs in {outdir}")
        return

    baseline = {}
    for sc in sorted({r["scenario"] for r in results}):
        b = [r["wall_s"] for r in results
             if r["scenario"] == sc and r["zram"] == "off" and r["mem_mib"] >= BASELINE_MIB and r["done"]]
        baseline[sc] = statistics.median(b) if b else None

    for r in results:
        r["verdict"], r["reasons"] = verdict(r, baseline[r["scenario"]])

    cols = [k for k in results[0] if not k.startswith("_")]
    for r in results:
        cols += [k for k in r if k not in cols and not k.startswith("_")]
    with open(outdir / "summary.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=cols, extrasaction="ignore")
        w.writeheader()
        w.writerows(results)

    cfg = defaultdict(list)
    for r in results:
        cfg[(r["scenario"], r["zram"], r["mem_mib"])].append(r)

    lines = ["# Agama memory measurement report", ""]
    lines.append("Baseline wall time (zram off, >= %d MiB): %s" % (BASELINE_MIB, ", ".join(
        f"{sc}={'n/a' if v is None else f'{v / 60:.1f} min'}" for sc, v in baseline.items())))
    lines.append("")
    lines.append(f"Hard failures (run FAIL): not finished, OOM, service restart, Firefox crash, wrong cmdline. "
                 f"A configuration passes when no run has a hard failure and the median memory-stall share "
                 f"(PSI some) is <= {STALL_OK_PCT}%. Rating: OK <= {STALL_OK_PCT}% < DEGRADED <= {STALL_POOR_PCT}% < POOR. "
                 "Wall time is informational.")
    lines.append("")
    lines.append("| scenario | zram | MiB | runs | pass | median wall (min) | median peak used (MiB) | median peak used+swap (MiB) | max swap (MiB) | PSI some share % | stall rating | verdict | reasons |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    cfg_verdict = {}
    for key in sorted(cfg):
        rs = cfg[key]
        n_pass = sum(r["verdict"] == "PASS" for r in rs)
        stall = statistics.median([r.get("psi_some_share_pct", 100) for r in rs])
        if all(r.get("boot_failure") for r in rs):
            rating = "NO BOOT"
        elif stall != stall:
            rating = "n/a"
        else:
            rating = "OK" if stall <= STALL_OK_PCT else "DEGRADED" if stall <= STALL_POOR_PCT else "POOR"
        ok = n_pass == len(rs) and rating == "OK"
        cfg_verdict[key] = ok
        med = lambda k: statistics.median([r[k] for r in rs if k in r]) if any(k in r for r in rs) else float("nan")
        note = "" if len(rs) >= 3 else " (<3 runs)"
        reasons = "; ".join(sorted({x for r in rs for x in r["reasons"].split("; ") if x}))
        lines.append(f"| {key[0]} | {key[1]} | {key[2]} | {len(rs)} | {n_pass} | {med('wall_s') / 60:.1f} | "
                     f"{med('peak_used_mib'):.0f} | {med('peak_footprint_mib'):.0f} | {max(r.get('peak_swap_mib', 0) for r in rs)} | "
                     f"{med('psi_some_share_pct'):.1f} | {rating} | {'PASS' if ok else 'FAIL'}{note} | {reasons} |")
    lines.append("")

    lines.append("## Result")
    lines.append("")
    for sc in sorted({k[0] for k in cfg}):
        for z, label in (("on", "minimum (zram on)"), ("off", "recommended (zram off)")):
            sizes = sorted(k[2] for k in cfg if k[0] == sc and k[1] == z and k[2] < BASELINE_MIB)
            # smallest size from which all tested larger sizes pass as well
            best = None
            for m in reversed(sizes):
                if cfg_verdict[(sc, z, m)]:
                    best = m
                else:
                    break
            lines.append(f"- **{sc}** {label}: " + (f"{best} MiB" if best else "not determined (no passing size below baseline)"))
    lines.append("")

    lines.append("## Peak breakdown per run")
    lines.append("")
    lines.append("| run | peak used | phase | by phase | groups at peak (PSS MiB) | PSS anon/file/shmem | top processes (PSS MiB) | verdict |")
    lines.append("|---|---|---|---|---|---|---|---|")
    for r in results:
        lines.append(f"| {r['dir']} | {r.get('peak_used_mib', '')} | {r.get('peak_phase', '')} | "
                     f"{r.get('peak_by_phase_mib', '')} | {r.get('groups_at_peak_mib', '')} | "
                     f"{r.get('peak_pss_anon_mib', '')}/{r.get('peak_pss_file_mib', '')}/{r.get('peak_pss_shmem_mib', '')} | "
                     f"{r.get('top_procs_at_peak', '')} | {r['verdict']} |")
    (outdir / "report.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    print(f"\nwritten: {outdir / 'summary.csv'}, {outdir / 'report.md'}")

    if args.plots:
        plots(results, outdir)


if __name__ == "__main__":
    main()
