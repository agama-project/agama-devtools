# Produces one "MEMLOG {json}" line from the files given as arguments:
#   /proc/uptime /proc/meminfo /proc/pressure/memory /proc/vmstat
#   /sys/block/zram*/mm_stat /proc/<pid>/comm /proc/<pid>/smaps_rollup
# Variables: phase (string), dfv (pre-rendered JSON members for df)
# All memory values are in kB (as in /proc), zram and df values in bytes.
#
# Files are read with getline in BEGIN (not as normal awk input), because
# gawk aborts on an unreadable input file, and processes may exit between
# the shell glob and the read. getline just returns -1 for those.

function rd(f, kind, pid,    line, n, i, kv, k) {
  while ((getline line < f) > 0) {
    n = split(line, fld, /[ \t]+/)
    if (kind == "uptime") { up = fld[1] }
    else if (kind == "meminfo") { k = fld[1]; sub(/:$/, "", k); mem[k] = fld[2] }
    else if (kind == "psi") {
      for (i = 2; i <= n; i++) { split(fld[i], kv, "="); psi[fld[1] "_" kv[1]] = kv[2] }
    }
    else if (kind == "vmstat") {
      if (fld[1] ~ /^(pswpin|pswpout|oom_kill|pgmajfault|pgscan_kswapd|pgscan_direct|pgsteal_kswapd|pgsteal_direct|workingset_refault_anon|workingset_refault_file)$/)
        vm[fld[1]] = fld[2]
    }
    else if (kind == "zram") {
      # mm_stat may have leading spaces
      if (fld[1] == "") { zorig += fld[2]; zcompr += fld[3]; zused += fld[4] }
      else { zorig += fld[1]; zcompr += fld[2]; zused += fld[3] }
    }
    else if (kind == "comm") { comm[pid] = line }
    else if (kind == "smaps") {
      if (fld[1] == "Pss:") pss[pid] = fld[2]
      else if (fld[1] == "Pss_Anon:") pan[pid] = fld[2]
      else if (fld[1] == "Pss_File:") pfi[pid] = fld[2]
      else if (fld[1] == "Pss_Shmem:") psh[pid] = fld[2]
      else if (fld[1] == "Swap:") swp[pid] = fld[2]
    }
  }
  close(f)
}

BEGIN {
  for (a = 1; a < ARGC; a++) {
    f = ARGV[a]; pid = ""
    if (f ~ /^\/proc\/[0-9]+\//) { split(f, parts, "/"); pid = parts[3] }
    if (f == "/proc/uptime") rd(f, "uptime")
    else if (f == "/proc/meminfo") rd(f, "meminfo")
    else if (f == "/proc/pressure/memory") rd(f, "psi")
    else if (f == "/proc/vmstat") rd(f, "vmstat")
    else if (f ~ /^\/sys\/block\/zram[0-9]+\/mm_stat$/) rd(f, "zram")
    else if (f ~ /\/comm$/) rd(f, "comm", pid)
    else if (f ~ /\/smaps_rollup$/) rd(f, "smaps", pid)
  }

  nproc = 0; psstotal = 0; pssanon = 0; pssfile = 0; pssshmem = 0
  for (p in pss) {
    c = comm[p]; gsub(/["\\]/, "_", c)
    g[c] += pss[p]; gs[c] += swp[p]; gn[c]++
    ga[c] += pan[p]; gf[c] += pfi[p]; gh[c] += psh[p]
    psstotal += pss[p]; pssanon += pan[p]; pssfile += pfi[p]; pssshmem += psh[p]; nproc++
  }

  printf "MEMLOG {\"t\":%s,\"phase\":\"%s\"", (up == "" ? 0 : up), phase

  printf ",\"mem\":{"; sep = ""
  for (k in mem)
    if (k ~ /^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapCached|Active\(anon\)|Inactive\(anon\)|Active\(file\)|Inactive\(file\)|Shmem|AnonPages|Mapped|Slab|SReclaimable|SUnreclaim|KernelStack|PageTables|SwapTotal|SwapFree|Committed_AS|Unevictable|Mlocked|Percpu|VmallocUsed|Dirty|Writeback|Zswap|Zswapped)$/) {
      printf "%s\"%s\":%s", sep, k, mem[k]; sep = ","
    }
  printf "}"

  printf ",\"psi\":{"; sep = ""
  for (k in psi) { printf "%s\"%s\":%s", sep, k, psi[k]; sep = "," }
  printf "}"

  printf ",\"vm\":{"; sep = ""
  for (k in vm) { printf "%s\"%s\":%s", sep, k, vm[k]; sep = "," }
  printf "}"

  printf ",\"zram\":{\"orig\":%d,\"compr\":%d,\"used\":%d}", zorig, zcompr, zused

  printf ",\"df\":{%s}", dfv

  # per process name: [pss_kB, swap_kB, count, pss_anon_kB, pss_file_kB, pss_shmem_kB]; skip tiny ones to keep lines short
  printf ",\"nproc\":%d,\"pss_total\":%d,\"pss_anon\":%d,\"pss_file\":%d,\"pss_shmem\":%d,\"procs\":{", nproc, psstotal, pssanon, pssfile, pssshmem; sep = ""
  for (c in g)
    if (g[c] >= 1024 || gs[c] >= 1024) { printf "%s\"%s\":[%d,%d,%d,%d,%d,%d]", sep, c, g[c], gs[c], gn[c], ga[c], gf[c], gh[c]; sep = "," }
  printf "}}\n"
  exit
}
