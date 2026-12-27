# agama-memtest

This harness measures how much RAM Agama needs for an **online openSUSE Leap 16.x install**
from a local ISO, on **x86_64 UEFI** (QEMU/KVM, OVMF), in 512 MiB steps. It covers two scenarios:

| scenario | boot | UI |
|---|---|---|
| `kiosk` | default `graphical.target` | gnome-kiosk + local Firefox |
| `headless` | `systemd.unit=multi-user.target` | none (install is driven by the profile) |

Each scenario runs with **zram on** (the default `zramswap.service`) and with **zram off**
(`systemd.mask=zramswap.service`):
- **zram off** shows the real requirement, which gives the *recommended* size.
- **zram on** shows the practical floor, which gives the *minimum* size.

Software is the same in every run: patterns `gnome` + `office` + `multimedia`, from the online
Leap OSS repo, on a 20 GiB virtio disk with the default storage proposal.

## How it works

```
stock Leap Agama ISO ──mkmedia──> 4 test ISOs (kiosk|headless × zram on|off)
   + /autoinst.json              boot options: inst.auto=file:///run/initramfs/live/autoinst.json
   + /memtest/{sampler.sh,       inst.finish=poweroff live.password=… console=ttyS0 console=tty0
       sample.awk,done.sh}       [+ systemd.unit=multi-user.target] [+ systemd.mask=zramswap.service]
```

1. Agama loads `autoinst.json` from the ISO. The ISO is visible at `/run/initramfs/live` in the live system.
2. The **pre** script starts `sampler.sh` as a transient unit (`memsampler.service`). Every 2 s it writes
   one `MEMLOG {json}` line to the virtio serial port `memlog`. On the host that port is the file
   `metrics.log`, so the sampler uses no guest RAM or disk for its output. Each line contains:
   - `/proc/meminfo`
   - `/proc/pressure/memory` (PSI)
   - swap and OOM counters from `/proc/vmstat`
   - zram `mm_stat`
   - `df` of `/`, `/run`, `/tmp`, `/dev/shm`
   - PSS/swap per process name, from `smaps_rollup`
   - the current phase
3. Phases are set by profile scripts:
   - `config`: profile loaded, product, repos, solver and proposals
   - `install`: written by `postPartitioning`; covers package download and RPM install
   - `post`: written by the **post** script (`done.sh`)

   `done.sh` also reports OOM kernel messages, failed units, service restarts and Firefox crash
   dumps, and finally sends a `done` event.
4. `inst.finish=poweroff` ends the run and QEMU exits. `run.sh` records exit code, wall time and timeout.
5. `analyze.py` turns all runs into `summary.csv` and `report.md`. With `--plots` it also draws graphs.

## Prerequisites (host)

- KVM (`/dev/kvm`), `qemu-x86` (`qemu-system-x86_64`, `qemu-img`), `qemu-ovmf-x86_64`
- `mksusecd` (provides `mkmedia`)
- `python3`; optionally `python3-matplotlib` for plots
- optionally `socat` for periodic screenshots, and a VNC viewer to watch (`localhost:5910`)
- a Leap 16.x Agama ISO, e.g. `agama-installer-Leap.x86_64-*.iso`
- about 25 GiB of free disk. Each run creates a 20 GiB sparse qcow2 and deletes it afterwards
  (set `KEEP_DISK=1` to keep it).

Run on a quiet host. Runs are strictly sequential, and other heavy load or network use on the
host affects the install-time criterion.

## Step by step

### 0. Configure

Edit `config.env`: `SRC_ISO`, the OVMF paths for your distro, and `CPUS` (keep it the same for
the whole campaign). Record the exact ISO build (file name and checksum) in your notes.

### 1. Build the ISOs

```sh
./mkisos.sh                 # 4 ISOs for the real runs
SMOKE=1 ./mkisos.sh         # 4 smoke ISOs (adds inst.install=0: profile is loaded, no install)
```

Check that the boot options landed in the default boot entry and that the files are there:

```sh
isoinfo -R -i isos/agama-memtest-kiosk-zramon.iso -x /boot/grub2/grub.cfg | grep -m3 linux
isoinfo -R -i isos/agama-memtest-kiosk-zramon.iso -f | grep -E 'autoinst|memtest'
```

### 2. Smoke test (about 10 min)

```sh
ISO_VARIANT=smoke TIMEOUT=600 ./run.sh kiosk    off 8192 1
ISO_VARIANT=smoke TIMEOUT=600 ./run.sh headless on  8192 1
```

The smoke runs don't power off, so they end at the timeout. That's expected. While a run is
going, watch it with `vncviewer localhost:5910` (root password `memtest`), or log in with
`ssh -p 2222 root@localhost` (port set by `SSH_PORT` in `config.env`; the host key changes on
every boot, so use `-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no`). Then check:

```sh
d=results/kiosk-zramoff-8192M-r1-smoke
grep -c '^MEMLOG ' $d/metrics.log                 # grows by ~30/min
grep sampler-start $d/metrics.log                 # cmdline, graphical=active, zram_devices=0
d=results/headless-zramon-8192M-r1-smoke
grep sampler-start $d/metrics.log                 # graphical=inactive, zram_devices>=1
./analyze.py --include-smoke                      # cmdline_check column must be "ok"
```

If `metrics.log` stays empty, check these:
- In `serial.log`, look for `MEMLOG` lines. The sampler falls back to ttyS0 when the virtio
  port is missing.
- In the live system, run `systemctl status memsampler` and `ls /run/initramfs/live/memtest`.

### 3. Baseline (8 GiB, zram off, 2 runs per scenario)

```sh
./matrix.sh baseline
./analyze.py
```

From `report.md` (*Peak breakdown*), note for each scenario:
- **peak used**: MemTotal − MemAvailable. This is the real working set, including tmpfs and overlay.
- the **phase** where the peak happens, and which process groups dominate it
- the baseline **wall time**, used as the reference for the 1.15× criterion

Also make sure the baseline install actually finished (`verdict PASS`). If the pattern set
doesn't resolve on your ISO, fix `overlay/autoinst.json` and rebuild the ISOs. To make the
install bigger, add `devel_basis` to the patterns if the Leap OSS repo provides it.

### 4. Bracket and full matrix

Pick 512 MiB steps from about *peak − 1 GiB* to *peak + 1 GiB*, and always include 2048. For
example, with a kiosk peak of about 2.7 GiB and a headless peak of about 1.6 GiB:

```sh
./matrix.sh 1024 1536 2048 2560 3072 3584 4096
# or per scenario:
SCENARIOS=headless ./matrix.sh 1024 1536 2048 2560
SCENARIOS=kiosk    ./matrix.sh 2048 2560 3072 3584 4096
```

This runs {kiosk, headless} × {zram on, off} × sizes × `RUNS` (3). The matrix script is
resumable, because finished runs are skipped. A run takes about 20–60 min, or longer when
memory is tight (hard limit `TIMEOUT`, 2 h by default), so the full matrix takes a day or
more. Narrow it with `SCENARIOS=`, `ZRAMS=` and `RUNS=`.

### 5. Analyze

```sh
./analyze.py --plots
```

The outputs are:
- `results/report.md`: one row per configuration with a PASS/FAIL verdict and reasons, then the
  **Result** section:
  - **minimum** = smallest size that passes with zram on, where all larger tested sizes pass too
  - **recommended** = the same, with zram off
- `results/summary.csv`: one row per run with all metrics
- `results/<run>/timeline.png`: used, Shmem, swap, zram and PSI over time, with phase markers
- `results/peaks.png`: peak used vs. VM size for each scenario and zram setting

**Verdict** (constants at the top of `analyze.py`):
- A run **fails hard** if the install did not finish (`done` event missing, or timeout), on an
  OOM kill, a restart of agama or display-manager, a Firefox crash dump, or a wrong cmdline.
- Otherwise a configuration is rated by the **median memory-stall share** of its runs: the
  share of the run in which some task was stalled on memory (PSI `some`, from the cumulative
  counter, so no sampling gaps):
  **OK** <= 5 %, **DEGRADED** <= 15 %, **POOR** above. A configuration **passes** when no run
  fails hard and the rating is OK. DEGRADED means "installs, but slow and laggy" and is
  where you'd want to look at the plots.
- Sustained-spike metrics (`psi_*_longest_s`), `psi_full_share_pct` and wall time are in
  `summary.csv` for reference only. They are not part of the verdict because a fixed spike
  limit flips on a few seconds near the border.

### 6. Manual check

Run this once at the size you want to recommend for kiosk mode. Start the zram-on kiosk
**smoke** ISO with that memory size (`ISO_VARIANT=smoke TIMEOUT=3600 ./run.sh kiosk on <MiB> manual`)
and use the UI over VNC:
- change patterns
- open the software selection
- recompute the storage proposal
- start the install from the UI

This covers UI paths that the profile doesn't touch. Watch `metrics.log` live with
`tail -f … | cut -c1-200`.

## Comparing another product (e.g. Tumbleweed)

Use a different ISO and a `TAG`; it keeps ISOs and results in `isos-<tag>/` and `results-<tag>/`:

```sh
export SRC_ISO=~/iso/agama-tumbleweed.iso PRODUCT=Tumbleweed TAG=tw
./mkisos.sh && ./matrix.sh baseline && ./analyze.py results-tw --plots
```

`PRODUCT` and `PATTERNS` (default `gnome office multimedia`) are written into the profile by
`mkisos.sh`; check that the patterns exist in that product. Tumbleweed uses a rolling repo, so
record the date; `meta.json` has the ISO path, product, patterns and tag of each run.

The sampler also records, per process name, the PSS split into anonymous, file-backed and shmem
pages (`pss_anon/file/shmem`). File-backed pages can be dropped and re-read, anonymous and shmem
ones need RAM or swap. The report shows this for the top processes at the peak.

## Swap and what "zram off" means

The profile uses `"generate": "mandatory"` for storage, so the target gets **no swap partition**
(swap is optional in the Leap product). With `zram off` the system therefore has no swap at all,
and a memory shortage ends in an OOM kill or a timeout. Earlier results, which used the default
proposal (a 2 GiB swap partition that Agama activates during the install), are not comparable;
keep them in a separate directory (`results-diskswap/`) and analyze with `./analyze.py results-diskswap`.
`peak used` (MemTotal - MemAvailable) does not include swapped-out pages; `peak used+swap`
is the real working set when the system swaps.

Wall time is informational only: online installs vary by about ±40 % with mirror and cache
state (the first run of a series is often slow), so it can't detect small slowdowns.

## Files

| file | purpose |
|---|---|
| `config.env` | all settings |
| `mkisos.sh` | builds the test ISOs with mkmedia |
| `run.sh` | one QEMU run: `./run.sh <kiosk\|headless> <on\|off> <MiB> <run_id>` |
| `matrix.sh` | sequential matrix or baseline |
| `analyze.py` | report, CSV, plots |
| `overlay/autoinst.json` | Agama profile (product, patterns, phase scripts) |
| `overlay/memtest/sampler.sh`, `sample.awk` | in-guest sampler |
| `overlay/memtest/done.sh` | end-of-install report (OOM, failed units, crashes) |

## Caveats

- **VM vs. real hardware.** Firefox renders with llvmpipe on `virtio-vga`, and so it uses more
  CPU and memory than on a real GPU. Both scenarios use the same virtual GPU.
- **MemTotal is below `-m`.** The kernel and firmware reserve some memory. The report shows both
  `mem_mib` (VM size) and `memtotal_mib`.
- **Network noise.** The install is online, so download speed changes wall time. Taking the
  median of 3 runs and putting the run index in the outer loop (`matrix.sh`) limits the effect.
  A run that fails only on the "slow" criterion is worth re-running.
- **Sampler blind spots.** The sampler starts with the pre script, so the time before Agama
  loads the profile (boot and the Firefox start-up) isn't sampled. Kernel OOM messages from that
  window still show up in `serial.log` and in `done.sh`'s journal scan.
- **Sampler overhead.** About one `awk` + `df` per 2 s, a few MiB in total. Change it with
  `MEMTEST_INTERVAL` in `sampler.sh` if needed.
