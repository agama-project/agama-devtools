# Agama memory measurement report

Baseline wall time (zram off, >= 8192 MiB): headless=11.0 min, kiosk=10.9 min

Hard failures (run FAIL): not finished, OOM, service restart, Firefox crash, wrong cmdline. A configuration passes when no run has a hard failure and the median memory-stall share (PSI some) is <= 5.0%. Rating: OK <= 5.0% < DEGRADED <= 15.0% < POOR. Wall time is informational.

| scenario | zram | MiB | runs | pass | median wall (min) | median peak used (MiB) | median peak used+swap (MiB) | max swap (MiB) | PSI some share % | stall rating | verdict | reasons |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| headless | off | 1024 | 3 | 0 | 14.7 | 825 | 825 | 0 | 5.0 | DEGRADED | FAIL | OOM; not finished |
| headless | off | 1536 | 3 | 3 | 14.2 | 1087 | 1087 | 0 | 1.4 | OK | PASS |  |
| headless | off | 8192 | 2 | 2 | 11.0 | 1273 | 1273 | 0 | 0.0 | OK | PASS (<3 runs) |  |
| headless | on | 512 | 1 | 0 | 0.8 | nan | nan | 0 | nan | NO BOOT | FAIL (<3 runs) | kernel panic at boot: initramfs unpacking failed (initrd does not fit in RAM); not finished |
| headless | on | 1024 | 3 | 3 | 14.9 | 718 | 1216 | 551 | 2.5 | OK | PASS |  |
| headless | on | 1536 | 3 | 3 | 13.6 | 850 | 1205 | 355 | 1.0 | OK | PASS |  |
| kiosk | off | 1536 | 1 | 0 | 30.0 | 1366 | 1366 | 0 | 36.0 | POOR | FAIL (<3 runs) | not finished (timeout) |
| kiosk | off | 2048 | 1 | 1 | 13.4 | 1803 | 1803 | 0 | 13.4 | DEGRADED | FAIL (<3 runs) |  |
| kiosk | off | 2560 | 3 | 3 | 18.9 | 1995 | 1995 | 0 | 2.9 | OK | PASS |  |
| kiosk | off | 8192 | 2 | 2 | 10.9 | 2084 | 2084 | 0 | 0.1 | OK | PASS (<3 runs) |  |
| kiosk | on | 1536 | 3 | 3 | 14.8 | 1202 | 2184 | 1220 | 26.8 | POOR | FAIL |  |
| kiosk | on | 2048 | 3 | 3 | 16.4 | 1484 | 2184 | 893 | 8.4 | DEGRADED | FAIL |  |
| kiosk | on | 2560 | 3 | 3 | 19.6 | 1645 | 2302 | 893 | 3.1 | OK | PASS |  |

## Result

- **headless** minimum (zram on): 1024 MiB
- **headless** recommended (zram off): 1536 MiB
- **kiosk** minimum (zram on): 2560 MiB
- **kiosk** recommended (zram off): 2560 MiB

## Peak breakdown per run

| run | peak used | phase | by phase | groups at peak (PSS MiB) | PSS anon/file/shmem | top processes (PSS MiB) | verdict |
|---|---|---|---|---|---|---|---|
| headless-zramoff-1024M-r1 | 802 | install | config=663 install=802 | other=266 zypp/rpm=29 systemd=19 agama=15 network=6 | // | Zypp-main=192, depmod=33, rpm=29, iscsiuio=17, systemd=7, agama=7, agama-autoinsta=6, iscsid=6 | FAIL |
| headless-zramoff-1024M-r2 | 825 | install | config=690 install=825 | other=299 systemd=21 agama=15 zypp/rpm=8 network=6 | // | Zypp-main=195, update-mime-dat=68, iscsiuio=17, rpm=8, systemd=8, agama=7, agama-autoinsta=6, iscsid=6 | FAIL |
| headless-zramoff-1024M-r3 | 860 | install | config=649 install=860 | other=312 zypp/rpm=24 systemd=19 agama=15 network=6 | // | Zypp-main=190, depmod=83, rpm=24, iscsiuio=17, systemd=7, agama=7, agama-autoinsta=6, iscsid=6 | FAIL |
| headless-zramoff-1536M-r1 | 1087 | install | config=679 install=1087 post=972 | other=264 zypp/rpm=223 systemd=24 agama=15 network=6 | // | rpm=223, Zypp-main=192, python3=33, iscsiuio=17, systemd=9, agama=7, systemd-journal=6, agama-autoinsta=6 | PASS |
| headless-zramoff-1536M-r2 | 1112 | install | config=672 install=1112 post=969 | other=266 zypp/rpm=222 systemd=24 agama=15 network=6 | // | rpm=222, Zypp-main=194, python3=33, iscsiuio=17, systemd=8, systemd-journal=7, agama=7, agama-autoinsta=6 | PASS |
| headless-zramoff-1536M-r3 | 1082 | install | config=659 install=1082 post=973 | other=266 zypp/rpm=222 systemd=24 agama=17 network=7 | // | rpm=222, Zypp-main=193, python3=33, iscsiuio=17, systemd=10, agama=8, agama-autoinsta=6, systemd-journal=6 | PASS |
| headless-zramoff-8192M-r1 | 1279 | install | config=930 install=1279 post=1142 | other=292 zypp/rpm=223 systemd=59 network=13 agama=13 | // | Zypp-main=244, rpm=223, systemd-journal=43, iscsiuio=17, NetworkManager=10, agama-autoinsta=9, systemd=8, iscsid=6 | PASS |
| headless-zramoff-8192M-r2 | 1267 | install | config=860 install=1267 post=1126 | other=317 zypp/rpm=222 systemd=60 network=13 agama=13 | // | Zypp-main=243, rpm=222, systemd-journal=43, python3=33, iscsiuio=17, NetworkManager=10, agama-autoinsta=9, systemd=8 | PASS |
| headless-zramon-1024M-r1 | 721 | install | config=662 install=721 post=668 | zypp/rpm=199 other=105 systemd=8 agama=6 network=2 | // | rpm=194, zstd=56, Zypp-main=23, iscsiuio=17, iscsid=6, dracut=5, systemd-journal=3, agama=3 | PASS |
| headless-zramon-1024M-r2 | 718 | install | config=655 install=718 post=680 | zypp/rpm=194 other=54 systemd=9 agama=5 network=5 | // | rpm=194, Zypp-main=17, iscsiuio=17, trust=9, iscsid=6, NetworkManager=5, systemd-journal=4, systemd=3 | PASS |
| headless-zramon-1024M-r3 | 705 | install | config=665 install=705 post=678 | zypp/rpm=178 other=61 systemd=9 agama=6 network=3 | // | rpm=178, Zypp-main=26, iscsiuio=17, systemctl=7, iscsid=6, systemd-journal=4, agama=3, systemd=3 | PASS |
| headless-zramon-1536M-r1 | 895 | install | config=664 install=895 post=786 | zypp/rpm=221 other=103 systemd=17 agama=11 network=6 | // | rpm=221, Zypp-main=72, iscsiuio=17, systemd-journal=6, systemd=6, iscsid=6, agama=5, NetworkManager=4 | PASS |
| headless-zramon-1536M-r2 | 843 | install | config=673 install=843 post=784 | zypp/rpm=203 other=100 systemd=19 agama=10 network=6 | // | rpm=203, Zypp-main=67, iscsiuio=17, systemd-journal=8, systemd=7, iscsid=6, NetworkManager=4, agama=4 | PASS |
| headless-zramon-1536M-r3 | 850 | install | config=687 install=850 post=795 | zypp/rpm=222 other=133 systemd=16 agama=9 network=5 | // | rpm=222, Zypp-main=67, python3=33, iscsiuio=17, systemd=6, iscsid=6, systemd-journal=6, agama=4 | PASS |
| headless-zramon-512M-r1 |  |  |  |  | // |  | FAIL |
| kiosk-zramoff-1536M-r1 | 1366 | install | config=930 install=1366 | firefox=392 other=248 desktop=142 systemd=17 agama=9 network=6 zypp/rpm=2 | // | firefox=249, Zypp-main=212, Isolated Web Co=94, gnome-kiosk=82, mutter-x11-fram=42, WebExtensions=21, iscsiuio=17, Socket Process=12 | FAIL |
| kiosk-zramoff-2048M-r1 | 1803 | install | config=1337 install=1803 post=1710 | firefox=415 other=272 zypp/rpm=222 desktop=118 systemd=20 agama=8 network=6 | // | firefox=258, rpm=222, Zypp-main=200, gnome-kiosk=76, Isolated Web Co=49, Privileged Cont=42, python3=33, Web Content=26 | PASS |
| kiosk-zramoff-2560M-r1 | 1913 | install | config=1431 install=1913 post=1762 | firefox=430 other=248 zypp/rpm=223 desktop=115 systemd=65 agama=9 network=8 | // | firefox=261, rpm=223, Zypp-main=212, gnome-kiosk=71, Isolated Web Co=56, systemd-hwdb=41, Privileged Cont=41, Web Content=31 | PASS |
| kiosk-zramoff-2560M-r2 | 1995 | install | config=1549 install=1995 post=1856 | firefox=470 other=309 zypp/rpm=208 desktop=140 systemd=24 agama=9 network=6 | // | firefox=268, Zypp-main=212, rpm=203, gnome-kiosk=76, Isolated Web Co=69, zstd=60, Privileged Cont=51, mutter-x11-fram=45 | PASS |
| kiosk-zramoff-2560M-r3 | 2130 | install | config=1504 install=2130 post=1962 | firefox=423 other=254 zypp/rpm=223 desktop=145 systemd=22 agama=9 network=6 | // | firefox=246, rpm=223, Zypp-main=212, gnome-kiosk=81, Isolated Web Co=62, mutter-x11-fram=45, Privileged Cont=44, Web Content=32 | PASS |
| kiosk-zramoff-8192M-r1 | 2075 | install | config=1564 install=2075 post=1943 | firefox=694 other=339 zypp/rpm=222 desktop=156 systemd=67 agama=12 network=10 | // | firefox=431, Zypp-main=259, rpm=222, Isolated Web Co=94, gnome-kiosk=90, Privileged Cont=84, systemd-journal=46, mutter-x11-fram=37 | PASS |
| kiosk-zramoff-8192M-r2 | 2092 | install | config=1530 install=2092 post=1946 | firefox=1158 other=300 desktop=187 systemd=30 agama=12 network=10 | // | Isolated Web Co=550, firefox=458, Zypp-main=254, gnome-kiosk=107, Privileged Cont=64, mutter-x11-fram=44, WebExtensions=37, Web Content=28 | PASS |
| kiosk-zramon-1536M-r1 | 1202 | install | config=971 install=1202 post=1045 | firefox=478 other=82 desktop=27 systemd=16 agama=4 network=3 | // | firefox=317, Isolated Web Co=101, Zypp-main=56, Web Content=38, gnome-kiosk=23, WebExtensions=18, iscsiuio=17, systemd-journal=11 | PASS |
| kiosk-zramon-1536M-r2 | 1230 | install | config=832 install=1230 post=1054 | firefox=525 other=91 desktop=29 systemd=14 agama=5 network=4 | // | firefox=326, Isolated Web Co=111, Zypp-main=64, Privileged Cont=48, gnome-kiosk=24, WebExtensions=20, iscsiuio=17, Web Content=15 | PASS |
| kiosk-zramon-1536M-r3 | 1192 | install | config=904 install=1192 post=1047 | firefox=475 other=82 desktop=25 systemd=14 agama=4 network=3 | // | firefox=302, Isolated Web Co=91, Zypp-main=55, Web Content=44, Privileged Cont=24, gnome-kiosk=21, iscsiuio=17, WebExtensions=10 | PASS |
| kiosk-zramon-2048M-r1 | 1468 | install | config=1301 install=1468 post=1226 | firefox=642 other=212 desktop=101 systemd=24 agama=9 network=7 | // | firefox=413, Zypp-main=175, Isolated Web Co=79, Web Content=61, gnome-kiosk=54, Privileged Cont=51, WebExtensions=29, mutter-x11-fram=25 | PASS |
| kiosk-zramon-2048M-r2 | 1484 | install | config=1235 install=1484 post=1244 | firefox=758 other=221 desktop=129 systemd=24 agama=9 network=7 | // | Isolated Web Co=370, firefox=267, Zypp-main=184, gnome-kiosk=80, Privileged Cont=47, Web Content=35, WebExtensions=29, mutter-x11-fram=26 | PASS |
| kiosk-zramon-2048M-r3 | 1518 | install | config=1226 install=1518 post=1205 | firefox=660 other=242 desktop=138 systemd=25 agama=9 network=7 | // | firefox=364, Zypp-main=204, Isolated Web Co=165, gnome-kiosk=86, Privileged Cont=50, Web Content=40, WebExtensions=30, mutter-x11-fram=28 | PASS |
| kiosk-zramon-2560M-r1 | 1645 | install | config=1373 install=1645 post=1376 | firefox=754 other=279 desktop=168 systemd=30 agama=10 network=9 | // | firefox=418, Zypp-main=239, Isolated Web Co=165, gnome-kiosk=97, Web Content=59, Privileged Cont=58, mutter-x11-fram=39, WebExtensions=31 | PASS |
| kiosk-zramon-2560M-r2 | 1645 | install | config=1598 install=1645 post=1390 | firefox=604 other=273 desktop=166 systemd=31 agama=10 network=9 | // | firefox=342, Zypp-main=232, gnome-kiosk=88, Web Content=77, Isolated Web Co=72, Privileged Cont=60, mutter-x11-fram=51, WebExtensions=28 | PASS |
| kiosk-zramon-2560M-r3 | 1733 | install | config=1492 install=1733 post=1497 | firefox=596 other=258 desktop=159 systemd=31 agama=10 network=8 | // | firefox=289, Zypp-main=218, Isolated Web Co=146, gnome-kiosk=83, Web Content=55, Privileged Cont=54, mutter-x11-fram=51, WebExtensions=28 | PASS |
