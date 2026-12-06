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
  <a href="https://github.com/Loretiks/bloom-router/releases/latest">Latest release</a>
</p>

<p align="center">
  <img src="docs/screenshots/home.png" width="200" alt="">&nbsp;
  <img src="docs/screenshots/servers.png" width="200" alt="">&nbsp;
  <img src="docs/screenshots/devices.png" width="200" alt="">
</p>

## Features

- Any VPN provider's subscription link, or single `vless://`, `vmess://`, `trojan://`, `ss://`, `hysteria2://`,
  WireGuard links and Xray JSON configs. Several subscriptions, expiry and data left, provider messages.
- Server picker with ping, favourites and **auto-select** with failover. Subscriptions refresh on a schedule.
- Per-device mode: through the VPN or direct (by MAC). Sites that bypass the VPN, with your own rules.
- **Kill Switch**, DNS through the VPN, IPv6 and QUIC blocking, anti-censorship (fragment, noise, mux),
  SOCKS5 proxy for the LAN.
- Live speed and traffic, exit IP, "What works" service check, encrypted settings backup.
- Light and dark theme, English and Russian.

## Requirements

- **OpenWrt 22.03 or newer** (23.05, 24.10, 25.12).
- **ARM64 (aarch64)** or **x86_64** CPU — check with `uname -m`. MIPS routers (e.g. MT7621) are not supported yet.
- **26 MB** of free flash, **128 MB** of RAM or more, internet access during installation.
- A router password: the panel uses the router's root password (LuCI → System → Administration).

## Install

Connect to the router (`ssh root@192.168.1.1`) and run:

```sh
wget -O /tmp/install.sh https://github.com/Loretiks/bloom-router/releases/latest/download/install.sh && sh /tmp/install.sh
```

The installer checks the firmware, CPU and free space, installs `kmod-nft-tproxy` and `kmod-nft-socket`, downloads
the build for your CPU, verifies its checksum and starts the service.

Then open **http://192.168.1.1:8090** (or LuCI → Services → Bloom), sign in with the router password, press **+**,
paste your subscription link and tap the orb.

**Update:** run the same command — settings are kept. **Remove:** `sh /usr/share/bloom/uninstall.sh`
(add `--purge` to delete settings too).

## Files

| Path | What |
|---|---|
| `/usr/bin/bloom` | the program: VPN core, traffic interception and web panel |
| `/etc/init.d/bloom` | service |
| `/etc/bloom/` | settings and subscriptions (kept across firmware upgrades) |
| `/usr/share/bloom/` | geo databases and the uninstall script |

Logs: `logread -e bloom`. Restart: `/etc/init.d/bloom restart`.

## Privacy

Bloom sends nothing to its developers. Subscription links and settings stay on the router. A device ID (HWID) is
sent to your VPN provider only if you turn it on. The exit IP is checked through the VPN at `cloudflare.com/cdn-cgi/trace`.

## License

The VPN core is [xray-rust](https://github.com/Loretiks/xray-rust) (MPL-2.0); its source, including all changes,
is in that fork.
