#!/bin/sh
# Bloom для роутеров OpenWrt — установка и обновление. https://github.com/Loretiks/bloom-router
#   sh install.sh                      — скачать последнюю сборку для этого роутера и поставить
#   sh install.sh /tmp/bloom-….tar.gz  — поставить из скачанного файла
# Настройки (/etc/bloom) при обновлении сохраняются.
set -e

# Каталог со сборками: $BASE_URL/bloom-<arch>.tar.gz и .sha256 (по умолчанию — последний выпуск на GitHub).
BASE_URL="${BLOOM_URL:-https://github.com/Loretiks/bloom-router/releases/latest/download}"

say() { printf '%s\n' "$*"; }
die() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "запустите от root"
[ -f /etc/openwrt_release ] || die "это не OpenWrt"
[ -x /sbin/fw4 ] || die "нужен OpenWrt 22.03 или новее (межсетевой экран fw4/nftables)"

case "$(uname -m)" in
	aarch64|arm64) ARCH=aarch64 ;;
	x86_64|amd64) ARCH=x86_64 ;;
	*) die "процессор $(uname -m) пока не поддерживается (есть сборки для ARM64 и x86_64)" ;;
esac

# Место: ~18 МБ программа + ~4 МБ гео-файлы.
FREE_KB=$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')
[ -z "$FREE_KB" ] && FREE_KB=$(df -k / | awk 'NR==2 {print $4}')
[ "${FREE_KB:-0}" -ge 26000 ] || die "мало места во флеш-памяти: свободно $((FREE_KB / 1024)) МБ, нужно 26 МБ"

# Модули ядра для перехвата (в стандартных образах их нет). Уже стоят — интернет не нужен.
if command -v apk >/dev/null 2>&1; then
	installed() { apk info -e "$1" >/dev/null 2>&1; }
	pm_update() { apk update >/dev/null; }
	pm_add() { apk add "$@" >/dev/null; }
else
	installed() { opkg list-installed "$1" 2>/dev/null | grep -q .; }
	pm_update() { opkg update >/dev/null; }
	pm_add() { opkg install "$@" >/dev/null; }
fi
NEED=""
for m in kmod-nft-tproxy kmod-nft-socket; do installed "$m" || NEED="$NEED $m"; done
if [ -n "$NEED" ]; then
	say "Модули ядра для перехвата трафика…"
	pm_update || die "не удалось обновить список пакетов — есть ли интернет у роутера?"
	# shellcheck disable=SC2086
	pm_add $NEED || die "не удалось поставить$NEED"
fi

PKG="$1"
if [ -z "$PKG" ]; then
	PKG=/tmp/bloom-$ARCH.tar.gz
	say "Загрузка Bloom ($ARCH)…"
	uclient-fetch -q -O "$PKG" "$BASE_URL/bloom-$ARCH.tar.gz" || die "не удалось скачать сборку"
	SUM=$(uclient-fetch -q -O - "$BASE_URL/bloom-$ARCH.tar.gz.sha256" | awk '{print $1}')
	[ "$(sha256sum "$PKG" | awk '{print $1}')" = "$SUM" ] || { rm -f "$PKG"; die "файл повреждён при загрузке, попробуйте ещё раз"; }
fi
[ -f "$PKG" ] || die "нет файла $PKG"
tar -tzf "$PKG" | grep -qx 'usr/bin/bloom' || die "$PKG — не сборка Bloom"
tar -xzOf "$PKG" usr/share/bloom/arch 2>/dev/null | grep -qx "$ARCH" || die "сборка не для этого процессора ($ARCH)"

say "Установка…"
[ -x /etc/init.d/bloom ] && /etc/init.d/bloom stop >/dev/null 2>&1 || true
tar -xzf "$PKG" -C /
[ -z "$1" ] && rm -f "$PKG"
/etc/init.d/bloom enable
/etc/init.d/bloom start
rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true

LAN_IP=$(uci -q get network.lan.ipaddr | cut -d/ -f1)
say ""
say "Готово: $(/usr/bin/bloom version)"
say "Панель Bloom: http://${LAN_IP:-192.168.1.1}:8090 (вход — пароль root роутера)"
say "Удалить: sh /usr/share/bloom/uninstall.sh"
