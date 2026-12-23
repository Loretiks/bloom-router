<p align="center">
  <img src="docs/logo.svg" width="88" alt="">
</p>

<h1 align="center">Bloom for routers</h1>

<p align="center">
  A VPN for the whole home: TV, console, laptops and guests' phones go through the VPN<br>
  without an app on each device. Managed in the browser, just like the Bloom app.
</p>

<p align="center">
  <a href="README.md">Русский</a> ·
  <a href="https://github.com/Loretiks/bloom-router/releases">Releases</a>
</p>

<p align="center">
  <img src="docs/screenshots/desktop-servers.png" width="820" alt="The Bloom panel on a computer: server list">
</p>

<p align="center">
  <img src="docs/screenshots/home.png" width="180" alt="">&nbsp;
  <img src="docs/screenshots/servers.png" width="180" alt="">&nbsp;
  <img src="docs/screenshots/devices.png" width="180" alt="">
  <br><sub>On a phone the panel looks like the Bloom app; on a computer it uses the full width of the screen.</sub>
</p>

> [!NOTE]
> **v0.1.1 — stable release.** Bloom runs for testers on OpenWrt (Xiaomi AX3000T, Cudy TR3000, netis NX32U and
> others), on Keenetic (Viva, Skipper DSL) and Netcraze (Hopper 4G+). Back up the router settings first and keep
> `bloom-off` in mind — it restores plain internet. Please report results in
> [Issues](https://github.com/Loretiks/bloom-router/issues), ideally with the report from Diagnostics.

## Features

**VPN services**
- Any VPN provider's subscription link, or single `vless://`, `vmess://`, `trojan://`, `ss://`, `hysteria2://`,
  WireGuard links and Xray JSON configs. Several subscriptions, expiry and data left, provider messages.
- Server picker with ping, favourites and hidden servers.
- **Auto-select:** traffic stays on the fastest live server of the subscription and moves to a backup when a server
  goes down. By default it goes by stability: servers are checked every minute, one that often misses checks isn't
  chosen, and of the rest the lowest average ping wins ("Connection → Server auto-select"; or by ping, as in the app).
  "Favorites first" picks among the starred servers and keeps the others in reserve.
- **Reserve server:** when the main server stops answering and reconnecting doesn't help, Bloom moves to a reserve one
  (another server, another subscription or auto-select) — at once if the ISP turned on "whitelists", and also when the
  ISP cuts connections to the server after 16 KB (small requests pass, pages don't finish loading; Bloom downloads
  32 KB through the VPN every 15 minutes and notices it itself). Once the main
  server is back, Bloom returns to it.
- Subscriptions refresh on a schedule; if the subscription link can't be reached directly, through the VPN.

**What goes through the VPN**
- **Devices:** each device is "through VPN" or "direct" (by MAC); new devices get the default mode. Each device's
  VPN traffic this month, and a limit in GB: once used up, the device goes direct until the 1st and doesn't spend the
  subscription's traffic.
- **Per-device rules:** up to eight devices with their own set — e.g. a mini-PC: only the Anthropic AI assistant and Telegram through the
  VPN, everything else direct. Phones with a private (random) MAC: "Recognize by name" moves the rules to the new
  address. Optionally the device gets the ISP's DNS over DHCP instead of the router's.
- **New devices in Telegram:** who joined, with which address and how it will go (through the VPN or not).
- **Routing:** ready profiles ("Russia direct", "Russia direct, no ads", "Only blocked sites through VPN",
  "Only lists and your rules through VPN") and your VPN provider's own profile if it sends one, plus your own rules:
  direct, through VPN, block. While the VPN is on, edits are applied with one button and the VPN reconnects once.
  Rules can be ports too: `port:7780-7795`, `tcp:443`, `udp:3478` (games whose servers have no names — direct).
  A rule can carry a comment (`kinozal.tv // torrents`), and rules can be grouped: a line `# Work` is the group of the
  rules under it.
- **A clear order:** the first match wins — your own rules → Zapret → sections (top to bottom, reorder them with the
  arrow) → ready lists → the profile.
- **Connections:** who goes where right now, through which server and by which rule; tap a connection to see the list
  and the entry that caught it.
- **Don't detect the site:** domains whose connections go to the address as is, without detecting the site from the
  traffic — for programs that break otherwise (Valorant voice, Vivox).
- **"Through VPN" suggestions:** Bloom notices sites that don't answer directly (the ISP chokes them) and offers to
  send them through the VPN — with one button, or by itself.
- **Ready-made lists in one click:** pick from a catalog and the router downloads the list and refreshes it daily —
  [ITDog](https://github.com/itdoginfo/allow-domains), [Tachyon](https://github.com/Dushnilin/tachyon-lists) (160+
  lists), [b4geoip](https://github.com/DanielLavrushin/b4geoip) (subnets of Telegram, Discord, Steam, hosting),
  [HaGeZi](https://github.com/hagezi/dns-blocklists) (ads and trackers, from the mild Light to the strict Pro++) or
  your own list by URL. Each goes through the VPN, direct, blocked or into a section; your own rules take priority.
- **Sections, like Podkop:** your own sites and lists through a server of their own — for example, YouTube through a
  server in Russia and everything else through the Netherlands. Any server of any subscription, auto-select among
  all servers of a subscription or only the ones you mark (say, three servers for YouTube), or a tunnel of the router
  itself (AmneziaWG, OpenVPN, the firmware's WireGuard client).
- **YouTube and Discord without the VPN (zapret):** the built-in [zapret](https://github.com/bol-van/zapret) gets
  around ISP throttling, so these sites go direct and don't use VPN traffic. The router picks the strategy itself
  ("Pick automatically") — separately for YouTube, Discord and your own sites, the fastest one; the running zapret
  stays on (testing goes through a separate queue). Only a page that loaded completely counts: cut off at 16 KB means
  it didn't help. If `nfqws` hangs, Bloom restarts it.
- **Discord voice through the VPN** with one switch (or direct through zapret).
- **Torrents direct** with one switch: seeding and downloads bypass the VPN. Bloom recognises them by how a
  connection starts; what the torrent client encrypts can go through the local proxy in "Everything direct" mode.
- **WireGuard server:** a phone with the WireGuard app connects home from anywhere and goes online by the same Bloom
  rules. Each device gets a QR code. Needs a public IP or DDNS. On Keenetic — the firmware's own server. Its clients go
  like other devices, always through the VPN or always direct — your choice.
- **Direct addresses at full speed:** when the decision only depends on the address, that traffic skips the VPN core
  and uses the router's normal forwarding, hardware offload included.
- **Kill Switch**, DNS through the VPN with a fallback server (1.1.1.1 ↔ 8.8.8.8), IPv6 and QUIC blocking.
- **Encrypted DNS (DoH and DoT):** Cloudflare, Google, Quad9, AdGuard (no ads), AdGuard and Cloudflare family filters,
  geo-unblocking DNS (MagicDNS, Bezmezhau, Dagami, malw.link, WebShift, Zapret DNS) or your own server; "Check speed"
  shows which one answers fastest. **Custom DNS entries:** name → address for the whole network, e.g. `nas.lan` → home
  server.
- **Two DNS servers at once:** the main one and the first backup are asked in parallel — the faster answer wins (on by
  default).
- **Backup DNS:** up to five, in your order. When the main one stops answering, Bloom moves to the first working backup
  and returns to the main one once it answers again.

**Reliability**
- **Self-healing:** every 30 seconds Bloom checks that the internet works through the VPN. If it doesn't, it resets
  connections, reconnects, refreshes the subscription; if the router itself is offline, it leaves the VPN alone.
- While the VPN server is down, DNS works as without Bloom, so sites that don't need the VPN keep opening (not with
  the Kill Switch on).
- **Who's to blame:** once a minute Bloom checks from the router, bypassing the VPN, the ISP gateway, a Russian and a
  foreign address, the VPN server and the internet through the VPN — and says what broke: the ISP, whitelists, the VPN
  server, connections to the VPN server cut off after 16 KB. Changes for the week are in Diagnostics and in Telegram,
  along with whether the ISP cuts Cloudflare sites directly.
- **ISP failure:** optionally, while the ISP breaks direct connections and the VPN works, "direct" sites temporarily
  go through the VPN; once direct connections work again, everything returns by itself.
- **Safe mode:** if the program keeps crashing on start, it comes up without traffic interception — the internet
  works and the panel says what happened.
- **Settings history:** before changes Bloom keeps a copy of the settings, rules, devices and zapret (last five).
  Something broke? "Backup → Automatic copies → Restore", or `bloom undo` over SSH.
- **Power loss doesn't spoil settings:** Bloom waits until a file is on flash. If one is damaged anyway, settings are
  restored from the history and subscriptions from the previous version of the file.

**Convenience**
- Light and dark theme, English and Russian. Live speed and traffic, exit IP.
- **Quick setup** after the first subscription (two questions), and **search** across the panel with Ctrl+K (⌘K).
- **Telegram bot:** create a bot with @BotFather and paste its token in the panel. The router messages you when the VPN
  or the internet goes down, the subscription runs out or an update is out; from the chat — `/status`, `/on`, `/off`,
  `/server`, `/routing`.
- **Diagnostics:** nine checks (internet, clock, kernel modules, other VPNs on the router, DNS, subscription, VPN,
  traffic interception, memory) and a one-click support report without subscription links, keys or passwords.
  **Stability** for the last day and week: how many outages, how many minutes without internet through the VPN, how
  many times Bloom reconnected by itself and why.
- **Connections:** what's open right now — which device, where to, through the VPN, direct or a section, how much
  was sent; search and a "close connection" button.
- **Terminal in the panel:** the router's command line right in the browser, no SSH needed. Off by default; works
  only with a panel password.
- "What works" service check, anti-censorship (fragment, noise, mux), SOCKS5 proxy for the LAN, encrypted settings
  backup.
- **Router load:** CPU, memory, flash and temperature at the bottom of the sidebar.
- **Maintenance:** scheduled router reboot (days and time) and cleanup — on demand or every night: leftover install
  files, the DNS cache and the memory cache.

## Requirements

- **OpenWrt 22.03 or newer** (23.05, 24.10, 25.12); Keenetic/Netcraze and ASUS with Asuswrt-Merlin — beta, via Entware.
- CPU: **ARM64**, **x86_64**, **ARMv7**, **MIPS** or **RISC-V 64** — check with `uname -m`, see the table below.
- About **24 MB** of free flash (about **17 MB** for the MIPS builds; routers with 16 MB of flash won't fit),
  **128 MB** of RAM or more, internet access during installation.
- A router password: the panel uses the router's root password (LuCI → System → Administration), or a separate panel
  password set with `bloom passwd`.

| CPU | `uname -m` | Examples | Build |
|---|---|---|---|
| ARM64 | `aarch64` | MediaTek Filogic (MT7981/MT7986/MT7988), Qualcomm IPQ60xx/IPQ807x, Rockchip, Raspberry Pi 4/5 | `aarch64` — **main** |
| x86_64 | `x86_64` | mini PCs, virtual machines | `x86_64` — **main** |
| ARMv7 | `armv7l` | Qualcomm IPQ40xx, Marvell Armada 38x (Linksys WRT3200ACM, Turris Omnia), MediaTek MT7623 | `armv7` — beta |
| MIPS little endian | `mips` | MediaTek MT7621 with 128 MB flash (Xiaomi Mi Router 3G, Redmi AC2100) | `mipsel` — beta |
| MIPS big endian | `mips` | Qualcomm Atheros QCA95xx with NAND (GL.iNet GL-AR750S, GL-AR300M) | `mips` — beta |
| RISC-V 64 | `riscv64` | RISC-V boards (StarFive VisionFive 2) | `riscv64` — beta |

**Beta** builds pass the same checks as the main ones (VPN, LAN traffic interception, DNS, panel), but so far only
on emulated CPUs, not on real routers. If you try one, please tell us how it went in
[Issues](https://github.com/Loretiks/bloom-router/issues).

The installer picks the build itself and refuses unsupported CPUs (MIPS64, 32-bit x86, ARMv5/v6, ARM without VFPv3)
without changing anything. Keenetic and Netcraze with stock firmware: beta, via Entware — [see below](#keenetic-and-netcraze-beta). ASUS with
Asuswrt-Merlin (and the gnuton fork): beta, via Entware — [see below](#asuswrt-merlin-beta).

## Install

Connect to the router (`ssh root@192.168.1.1`) and run:

```sh
wget -O /tmp/install.sh https://github.com/Loretiks/bloom-router/releases/latest/download/install.sh && sh /tmp/install.sh
```

If github.com is blocked from the router, fetch the installer from jsDelivr instead — it then uses mirrors on its own:

```sh
wget -O /tmp/install.sh https://cdn.jsdelivr.net/gh/Loretiks/bloom-router@main/install.sh && sh /tmp/install.sh
```

The installer checks the firmware, CPU, free space, the router clock and conflicting proxies (Podkop, Passwall,
SSClash…; zapret and youtubeUnblock don't conflict — they only rewrite outgoing packets). It then downloads the package for your CPU and OpenWrt version: `.apk` for 25.12+, `.ipk` for
22.03–24.10, or a `.tar.gz` archive. If github.com is unreachable it tries the mirrors `ghfast.top`, `gh-proxy.com`,
`gh-proxy.org` and `ghproxy.net`; when Bloom is already installed with the VPN on, it downloads from github.com
through the VPN (updates from the panel are downloaded by the service itself the same way). Every file is checked
against `SHA256SUMS`, which comes from github.com when it is reachable. The new program is test-run **before** anything on the router changes. After that the installer adds
`kmod-nft-tproxy` / `kmod-nft-socket` if missing, installs the package with `apk` / `opkg` and starts the service.
If anything fails, the router is left with plain internet. The log is in `/tmp/bloom-install.log`.

**From your own script or package manager:** run the installer with `-y` — it asks nothing, and the same command
updates; exit code 0 means installed. The core is xray-rust, so `sing-box` and `xray` packages aren't needed. Stop
Podkop, Passwall, OpenClash and other programs that intercept traffic first: with `-y` the installer only warns.

Flags (`sh /tmp/install.sh --help`): `-y`, `--dry-run`, `--version v1.0.0`, `--format apk|ipk|tar`, `--arch`,
`--proxy http://…|socks5h://…` (socks needs `curl`), `--mirror https://…/`, `--local <file>`, `--uninstall [--purge]`.

Offline: download `install.sh`, `SHA256SUMS` and `bloom-<cpu>-<version>.apk` (or `.ipk` / `.tar.gz`; `<cpu>` is
`aarch64`, `x86_64`, `armv7`, `mipsel`, `mips` or `riscv64`) from the
[latest release](https://github.com/Loretiks/bloom-router/releases/latest), copy them to `/tmp` on the router and run
`sh /tmp/install.sh --local /tmp/bloom-aarch64-1.0.0.apk`.

Then open **http://192.168.1.1:8090** (or the address the installer printed, or LuCI → Services → Bloom), sign in
with the router password, press **+**
(**Add VPN** on a computer), paste your subscription link and turn the VPN on. Pick a server or **auto-select** in the
server list.

**Update from the panel:** **About → "Update now"**; with **"Update automatically"** (on by default) Bloom installs new
versions at night, 3:00–6:00 router time. Available from 0.1.0-beta.2.

**Update manually:** run the same command — settings are kept and the VPN comes back on if it was on. Afterwards the installer
checks that the new version is up (service, panel, and internet through the VPN if it worked before the update) and
puts the previous program back if it isn't. Bloom is a regular package (`apk info bloom` / `opkg status bloom`), but it
is not in the OpenWrt feeds, so only the installer updates it.

**Remove:** `sh /usr/share/bloom/uninstall.sh` — settings stay in `/etc/bloom` with a copy in
`/etc/bloom-backup-<date>`; add `--purge` to delete them. `apk del bloom` / `opkg remove bloom` work too. The router is
always left with plain internet.

**Lost internet?** Run `bloom-off`. It works even if the program is broken: it turns the VPN off (it stays off after a
reboot), stops the service, removes traffic interception and restores normal DNS. Turn it back on with `bloom on`.

**Firmware upgrades (sysupgrade):** Bloom survives them. The program, the service and the settings are kept, and
the VPN comes back after the reboot. The kernel modules are re-downloaded automatically within minutes (internet
needed). Run the install command again to re-register the package in the new firmware's package list. For server-built
images (Attended Sysupgrade, `owut`), leave `bloom` out of the package list: it is not in the OpenWrt feeds.

## Keenetic and Netcraze (beta)

On stock Keenetic / Netcraze firmware Bloom installs into Entware (the package system on a USB drive); the panel and
everything else work as on OpenWrt. **Beta:** runs for testers on Keenetic Viva (NC-1913) and Skipper DSL (KN-2112)
with KeeneticOS 5.0x and on Netcraze Hopper 4G+ (NC-2312), under Entware; ARM64 was tested in an emulator. Other models — please tell us
how it went.

You need Entware on a USB drive (Keenetic's official guide), the **"Open packages support"** and **"Netfilter subsystem
kernel modules"** components, and an Entware architecture of `aarch64`, `mipsel` or `mips` (`opkg print-architecture`).
Over SSH into Entware (usually `ssh root@192.168.1.1 -p 222`):

```sh
opkg update && opkg install curl
curl -fsSLo /tmp/install.sh https://github.com/Loretiks/bloom-router/releases/latest/download/install.sh
sh /tmp/install.sh
bloom passwd
```

Set a panel password with `bloom passwd`. Files: program `/opt/sbin/bloom`, service `/opt/etc/init.d/S99bloom`,
settings `/opt/etc/bloom/` (`service.conf`: `BLOOM_LAN=br0,br1` to include the guest segment), log
`/opt/var/log/bloom.log`. Remove: `sh /opt/share/bloom/uninstall.sh [--purge]`.

The **WireGuard server** on Keenetic is set up in the firmware ("Internet → Other connections → WireGuard"); select
it in Bloom's "WireGuard server" and its clients go through Bloom like devices at home. **zapret** on Keenetic uses
iptables (NFQUEUE) and needs the same "Netfilter subsystem kernel modules" component.

**Keenetic web interface on port 443.** Bloom routes its traffic around the firmware rules for this port, and
Diagnostics warns when 443 is taken. If HTTPS sites still don't open through Bloom (while Bloom's SOCKS works), move
HTTPS access to the router to another port: "Users and access" — turn HTTPS off, set a port such as 8443, turn it back
on. Just changing the port may not be enough — the firmware can keep listening on both; the "Port 443 on the router"
warning in Diagnostics should go away (or `netstat -lnt | grep :443` over SSH prints nothing).

**All cores for networking.** On multi-core Keenetic models one CPU core handles packets from the network cards by
default, and VPN speed hits its limit. "Connection → Speed → All cores for networking" turns on RPS and RFS across all
cores; below the switch you can keep only some cores: on MT7621 (Keenetic Viva and others) one free core is sometimes
faster than all of them — compare the speed. Turning it off or stopping Bloom restores the firmware values. On OpenWrt the system does this itself
(`packet_steering`).

**Is traffic really going through Bloom?** While the VPN is on, the router has iptables rules
(`iptables-save -t mangle | grep BLOOM`) and a routing rule (`ip rule show`: `fwmark 0xb1 lookup 177`) — with any
profile, including "Only lists and your rules through VPN". If they're missing, the firmware removed them: Bloom
checks every 30 seconds, puts them back and tells you in the panel if they keep disappearing. Easiest: **Diagnostics
→ Device traffic interception** and **Connections**, which show every connection of a laptop and where it goes.

## Asuswrt-Merlin (beta)

On ASUS routers with [Asuswrt-Merlin](https://www.asuswrt-merlin.net) (and the gnuton fork for models like the
TUF-AX5400) Bloom installs into Entware, as on Keenetic. The firmware stays in charge of DHCP, device names, static
leases and the ASUS web UI; Bloom intercepts device traffic and DNS.

> **Beta.** Tested in an emulator set up like Merlin (hooks, the firmware's dnsmasq, nvram); on real ASUS routers only
> the installer has been checked so far. If you try it, please send the Diagnostics report in
> [Issues](https://github.com/Loretiks/bloom-router/issues).

**You need:** Entware on a USB drive (easiest via `amtm`, item `ep`); "Administration → System → **Enable JFFS custom
scripts and configs**" = Yes (the installer turns it on if needed); Entware architecture `armv7-3.2` (Broadcom
BCM675x/BCM490x: RT-AX58U, TUF-AX5400, RT-AX86U…) or `aarch64-3.10` — check with `opkg print-architecture`.

```sh
curl -fsSLo /tmp/install.sh https://github.com/Loretiks/bloom-router/releases/latest/download/install.sh
sh /tmp/install.sh
bloom passwd
```

The panel is at **http://192.168.50.1:8090** (your router's address).

**What Bloom changes in the firmware:** one line tagged `# Bloom` in each of `/jffs/scripts/firewall-start`,
`nat-start`, `wan-event`, `dnsmasq.postconf` (your own lines stay; missing files are created). The firmware rebuilds
its firewall several times in a row — Bloom re-adds its rules once, when it's done. The firmware's dnsmasq keeps
running but asks Bloom instead of the ISP's DNS while Bloom is on; turn Bloom off or remove it and dnsmasq is back to
normal. Scheduled reboot uses `service reboot`, no `cru` needed. `sh /opt/share/bloom/uninstall.sh` removes Bloom's
lines from `/jffs/scripts`.

**Moving from XRAYUI:** if XRAYUI is installed, the panel shows "Router → Move from XRAYUI": servers (as an "XRAYUI"
subscription), direct / proxy / block rules, sniffing exclusions and device modes. "Stop XRAYUI" there stops it and
turns off its autostart. To bring XRAYUI back: enable its autostart and press Start (or `/jffs/scripts/xrayui start`).
`geosite:` categories missing from Bloom's geo data (google, anthropic, discord, meta…) become ready-made lists: the
ITDog list of the same service or the category itself from XRAYUI's geo files on the router. Rules by device address
become per-device rules. While XRAYUI runs, Bloom won't turn the VPN on by itself — it first offers to move the
settings and stop XRAYUI.

## Commands and files

```sh
bloom off | bloom on          # VPN off (plain internet) / on
bloom-off                     # emergency: stop everything and restore plain internet
bloom passwd                  # separate panel password (bloom passwd -d: back to the router password)
bloom undo                    # restore the settings from before the last series of edits
bloom port                    # panel address; bloom port 8091 moves the panel to another port
/etc/init.d/bloom restart     # restart the service
logread -e bloom | tail -50   # log
```

| Path | What |
|---|---|
| `/usr/bin/bloom` | the program: VPN core, traffic interception and web panel |
| `/etc/init.d/bloom` | service |
| `/etc/bloom/` | settings, subscriptions, device and site rules (kept across firmware upgrades) |
| `/usr/share/bloom/` | geo databases, `uninstall.sh` and `restore.sh` |
| `/usr/sbin/bloom-off` | emergency switch back to plain internet |
| `/etc/uci-defaults/99-bloom`, `/lib/upgrade/keep.d/bloom` | survive firmware upgrades |

**Port 8090 already taken?** Another program on the router may hold it (on Keenetic, for example, `torserv`). Bloom
then opens the panel on the next free port (8091…8100) and says so in the log; the installer prints the right address
straight away. `bloom port` shows the current address, `bloom port 8091` moves the panel to port 8091 right away
(without restarting the VPN), and `bloom port 8090` goes back to the default. The port is saved with the settings
(`/etc/bloom/panel-port`, on Keenetic `/opt/etc/bloom/panel-port`), survives updates, and the LuCI **Services →
Bloom** link follows it.

With the **Kill Switch** on, stopping the service keeps devices routed "through VPN" offline; use `bloom off` to
lift it. Something wrong? **Diagnostics → Download support report** and attach the file to an
[issue](https://github.com/Loretiks/bloom-router/issues).

## Privacy

Bloom sends nothing to its developers. Subscription links and settings stay on the router. A device ID (HWID) is
sent to your VPN provider only if you turn it on. The VPN check and the exit IP go through the VPN to
`cp.cloudflare.com` and `cloudflare.com/cdn-cgi/trace`; the 16 KB cut-off check downloads 32 KB from
`speed.cloudflare.com` (through the VPN every 15 minutes, about 90 MB a month; directly every half hour). zapret is downloaded from GitHub (or a mirror) when you turn it
on and checked against its SHA-256; "Pick automatically" opens `www.youtube.com` and `discord.com` (and your zapret sites)
directly. The support report is only made when you press the button and is never sent anywhere by itself. The panel
terminal is off by default and doesn't work without a panel password. The Telegram bot only works once you paste your
own bot's token: then the router talks to `api.telegram.org` (through the VPN when it's on) and writes only to the chats
you linked; the token stays on the router in `/etc/bloom/telegram.json`. When the VPN server doesn't answer, the reserve
server feature checks directly whether connections to 1.1.1.1, 8.8.8.8, 9.9.9.9 and Yandex addresses (77.88.8.8,
87.250.250.242) open — that's how it spots "whitelists"; no data is sent. Device traffic and "Through VPN" suggestions
are counted on the router and go nowhere.

## License

- The VPN core is [xray-rust](https://github.com/Loretiks/xray-rust/tree/openwrt-tproxy) (MPL-2.0); its source, including all router
  changes, is in that fork.
- Geo databases are trimmed files from
  [runetfreedom/russia-v2ray-rules-dat](https://github.com/runetfreedom/russia-v2ray-rules-dat) (GPL-3.0).
- Ready-made lists are not shipped with Bloom: the router downloads them from the authors' repositories —
  [itdoginfo/allow-domains](https://github.com/itdoginfo/allow-domains),
  [Dushnilin/tachyon-lists](https://github.com/Dushnilin/tachyon-lists),
  [ushan0v/forkop-lists](https://github.com/ushan0v/forkop-lists) (GPL-3.0),
  [DanielLavrushin/b4geoip](https://github.com/DanielLavrushin/b4geoip) (MIT),
  [hagezi/dns-blocklists](https://github.com/hagezi/dns-blocklists) (GPL-3.0).
- [zapret](https://github.com/bol-van/zapret) (MIT) is not shipped either: the router downloads `nfqws` from the official
  release when you turn on "YouTube and Discord without VPN".
- The panel terminal uses [xterm.js](https://github.com/xtermjs/xterm.js) (MIT).
