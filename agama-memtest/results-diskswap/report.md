# Agama memory measurement report

Baseline wall time (zram off, >= 8192 MiB): headless=13.8 min, kiosk=13.2 min

Criteria: finished, no OOM/restart/firefox crash, PSI full avg10 >= 5.0% for at most 30s in a row, PSI some avg10 >= 10.0% for at most 30s in a row, (wall time is informational). A configuration passes when all its runs pass.

| scenario | zram | MiB | runs | pass | median wall (min) | median peak used (MiB) | median peak used+swap (MiB) | max swap (MiB) | PSI some share % | verdict | reasons |
|---|---|---|---|---|---|---|---|---|---|---|---|
| headless | off | 1024 | 3 | 3 | 9.6 | 649 | 1049 | 476 | 2.8 | PASS |  |
| headless | off | 1536 | 3 | 3 | 9.3 | 817 | 1088 | 285 | 1.1 | PASS |  |
| headless | off | 2048 | 3 | 3 | 9.3 | 891 | 1110 | 252 | 0.6 | PASS |  |
| headless | off | 8192 | 2 | 2 | 13.8 | 1262 | 1262 | 0 | 0.0 | PASS (<3 runs) |  |
| headless | on | 1024 | 3 | 3 | 10.8 | 706 | 1207 | 565 | 3.2 | PASS |  |
| headless | on | 1536 | 3 | 3 | 9.3 | 878 | 1209 | 352 | 1.5 | PASS |  |
| headless | on | 2048 | 3 | 3 | 9.3 | 1001 | 1277 | 298 | 0.8 | PASS |  |
| kiosk | off | 8192 | 2 | 2 | 13.2 | 2173 | 2180 | 10 | 0.1 | PASS (<3 runs) |  |

## Result

- **headless** minimum (zram on): 1024 MiB
- **headless** recommended (zram off): 1024 MiB
- **kiosk** minimum (zram on): not determined (no passing size below baseline)
- **kiosk** recommended (zram off): not determined (no passing size below baseline)

## Peak breakdown per run

| run | peak used | phase | by phase | groups at peak (PSS MiB) | verdict |
|---|---|---|---|---|---|
| headless-zramoff-1024M-r1 | 655 | install | config=655 install=655 post=640 | other=255 systemd=30 network=10 agama=10 | PASS |
| headless-zramoff-1024M-r2 | 646 | config | config=646 install=646 post=631 | other=272 systemd=24 network=13 agama=11 | PASS |
| headless-zramoff-1024M-r3 | 649 | post | config=646 install=644 post=649 | other=172 zypp/rpm=22 agama=15 systemd=13 network=2 | PASS |
| headless-zramoff-1536M-r1 | 831 | install | config=673 install=831 post=808 | zypp/rpm=223 other=168 systemd=17 agama=7 network=6 | PASS |
| headless-zramoff-1536M-r2 | 815 | install | config=658 install=815 post=766 | zypp/rpm=208 other=188 systemd=17 agama=7 network=6 | PASS |
| headless-zramoff-1536M-r3 | 817 | install | config=682 install=817 post=768 | zypp/rpm=208 other=186 systemd=17 agama=7 network=7 | PASS |
| headless-zramoff-2048M-r1 | 928 | install | config=776 install=928 post=826 | zypp/rpm=223 other=183 systemd=31 network=8 agama=7 | PASS |
| headless-zramoff-2048M-r2 | 891 | install | config=771 install=891 post=828 | zypp/rpm=225 other=155 systemd=36 network=9 agama=8 | PASS |
| headless-zramoff-2048M-r3 | 860 | install | config=734 install=860 post=815 | zypp/rpm=208 other=202 systemd=31 network=8 agama=6 | PASS |
| headless-zramoff-8192M-r1 | 1271 | install | config=887 install=1271 post=1159 | other=319 zypp/rpm=222 systemd=61 network=13 agama=13 | PASS |
| headless-zramoff-8192M-r2 | 1252 | install | config=903 install=1252 post=1160 | other=320 zypp/rpm=222 systemd=63 network=13 agama=13 | PASS |
| headless-zramon-1024M-r1 | 706 | install | config=668 install=706 post=683 | zypp/rpm=199 other=42 systemd=9 agama=6 network=3 | PASS |
| headless-zramon-1024M-r2 | 678 | install | config=653 install=678 post=678 | zypp/rpm=210 other=49 systemd=10 network=5 agama=3 | PASS |
| headless-zramon-1024M-r3 | 708 | install | config=648 install=708 post=648 | zypp/rpm=199 other=55 systemd=9 agama=4 network=2 | PASS |
| headless-zramon-1536M-r1 | 879 | install | config=711 install=879 post=792 | zypp/rpm=221 other=98 systemd=16 agama=9 network=8 | PASS |
| headless-zramon-1536M-r2 | 878 | install | config=676 install=878 post=768 | zypp/rpm=223 other=95 systemd=54 network=5 agama=5 | PASS |
| headless-zramon-1536M-r3 | 877 | install | config=672 install=877 post=778 | zypp/rpm=223 other=135 systemd=14 agama=6 network=5 | PASS |
| headless-zramon-2048M-r1 | 1001 | install | config=784 install=1001 post=840 | zypp/rpm=224 other=117 systemd=56 network=6 agama=4 | PASS |
| headless-zramon-2048M-r2 | 1050 | install | config=787 install=1050 post=870 | zypp/rpm=224 other=146 systemd=27 network=10 agama=7 | PASS |
| headless-zramon-2048M-r3 | 951 | install | config=770 install=951 post=857 | zypp/rpm=223 other=188 systemd=32 network=9 agama=8 | PASS |
| kiosk-zramoff-8192M-r1 | 2182 | install | config=1439 install=2182 post=2089 | firefox=650 other=296 zypp/rpm=224 desktop=183 systemd=83 agama=12 network=10 | PASS |
| kiosk-zramoff-8192M-r2 | 2164 | install | config=1583 install=2164 post=2055 | firefox=633 other=297 zypp/rpm=194 desktop=162 systemd=67 agama=12 network=10 | PASS |
