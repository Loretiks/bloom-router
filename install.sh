#!/bin/sh
# Bloom для роутеров — установка, обновление и удаление. https://github.com/Loretiks/bloom-router
# OpenWrt 22.03+ (пакет apk/ipk или архив) и Entware на роутерах со своей прошивкой — Keenetic (всё в /opt).
#   sh install.sh              поставить или обновить: процессор, формат пакета и зеркало выбираются сами
#   sh install.sh --help       все флаги
# Настройки (/etc/bloom, на Entware — /opt/etc/bloom) при обновлении сохраняются. Журнал — /tmp/bloom-install.log.

REPO=Loretiks/bloom-router
# Зеркала GitHub (префикс + полный адрес файла на github.com) — если github.com с роутера недоступен.
MIRRORS="https://ghfast.top/ https://gh-proxy.com/ https://gh-proxy.org/ https://ghproxy.net/"
# Открытый ключ usign (вторая строка файла .pub) для проверки подписи SHA256SUMS. Пусто — подпись не проверяется.
# Если ключ задан, без верной SHA256SUMS.sig установка не идёт. Как создать ключ — в scripts/release.sh.
SIGN_KEY=""
ARCHS="aarch64 x86_64 armv7 mipsel mips riscv64"
LOG=/tmp/bloom-install.log
WORK=/tmp/bloom-install
LAST_MIRROR=/tmp/bloom-mirror

usage() {
	cat <<'EOF'
Bloom для роутеров (OpenWrt; Keenetic и другие с Entware) — установка, обновление и удаление.

  sh install.sh [флаги]

  -y, --yes             ничего не спрашивать
  -n, --dry-run         всё проверить и скачать, но ничего не менять
  --arch <процессор>    aarch64, x86_64, armv7, mipsel, mips, riscv64 (по умолчанию — определить)
  --format <формат>     auto (по умолчанию), apk (OpenWrt 25.12+), ipk (22.03–24.10), tar (архив; на Entware — только он)
  --version <версия>    например v0.2.0 (по умолчанию — последняя)
  --proxy <адрес>       прокси для загрузки: http://host:port, https://…, socks5h://host:port (socks — нужен curl)
  --mirror <префикс>    своё зеркало GitHub, пробуется первым: <префикс>https://github.com/…/файл
  --local <файл>        поставить скачанный файл (.apk, .ipk или .tar.gz); рядом может лежать SHA256SUMS
  --uninstall           удалить Bloom (настройки остаются; с --purge — удалить и их)
  -h, --help            эта справка

Если Bloom уже стоит и VPN включён, файлы качаются через него. Без доступа к github.com установщик сам пробует
зеркала: ghfast.top, gh-proxy.com, gh-proxy.org, ghproxy.net.
Журнал: /tmp/bloom-install.log
EOF
}

# --- сообщения --------------------------------------------------------------------------------------------------

log() { printf '%s\n' "$*" >> "$LOG"; }
say() { printf '%s\n' "$*"; log "$*"; }
warn() { printf 'Внимание: %s\n' "$*"; log "Внимание: $*"; }
die() {
	printf 'Ошибка: %s\n' "$*" >&2
	log "Ошибка: $*"
	printf 'Подробности — в журнале %s\n' "$LOG" >&2
	cleanup_work
	exit 1
}
cleanup_work() { rm -rf "$WORK"; }

# Спросить «да/нет». Только в терминале и без -y; иначе — «да».
confirm() {
	[ "$YES" = 1 ] && return 0
	[ -t 0 ] || return 0
	printf '%s [y/N] ' "$1"
	read -r answer
	case "$answer" in y|Y|yes|Yes|д|Д|да|Да) return 0 ;; esac
	return 1
}

# --- флаги ------------------------------------------------------------------------------------------------------

YES=0
DRY=0
ARCH_OPT=""
FORMAT=auto
# Выпуск по умолчанию. Пока обычных выпусков нет — открытый тест (pre-release: releases/latest на него не указывает).
# С первым обычным выпуском — снова latest.
TAG=v0.1.0-beta.10
PROXY=""
CUSTOM_MIRRORS=""
LOCAL=""
UNINSTALL=0
PURGE=0

# Есть ли программа: ищем в PATH сами — busybox 1.25 на Asuswrt-Merlin собран без встроенной `command`.
have() {
	case "$1" in */*) [ -f "$1" ] && [ -x "$1" ]; return ;; esac
	_have_ifs=$IFS; IFS=:
	for _have_d in $PATH; do
		if [ -f "${_have_d:-.}/$1" ] && [ -x "${_have_d:-.}/$1" ]; then IFS=$_have_ifs; return 0; fi
	done
	IFS=$_have_ifs
	return 1
}
need_value() { [ -n "$2" ] || die "после $1 нужно значение (sh install.sh --help)"; }
while [ $# -gt 0 ]; do
	case "$1" in
		-y|--yes) YES=1 ;;
		-n|--dry-run) DRY=1 ;;
		--arch) need_value "$1" "$2"; ARCH_OPT=$2; shift ;;
		--arch=*) ARCH_OPT=${1#*=} ;;
		--format) need_value "$1" "$2"; FORMAT=$2; shift ;;
		--format=*) FORMAT=${1#*=} ;;
		--version) need_value "$1" "$2"; TAG=$2; shift ;;
		--version=*) TAG=${1#*=} ;;
		--proxy) need_value "$1" "$2"; PROXY=$2; shift ;;
		--proxy=*) PROXY=${1#*=} ;;
		--mirror) need_value "$1" "$2"; CUSTOM_MIRRORS="$CUSTOM_MIRRORS $2"; shift ;;
		--mirror=*) CUSTOM_MIRRORS="$CUSTOM_MIRRORS ${1#*=}" ;;
		--local) need_value "$1" "$2"; LOCAL=$2; shift ;;
		--local=*) LOCAL=${1#*=} ;;
		--uninstall) UNINSTALL=1 ;;
		--purge) PURGE=1 ;;
		-h|--help) usage; exit 0 ;;
		-*) printf 'Неизвестный флаг: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
		*) LOCAL=$1 ;;  # как раньше: sh install.sh /tmp/bloom-….tar.gz
	esac
	shift
done
case "$FORMAT" in auto|apk|ipk|tar) ;; *) printf 'Формат: auto, apk, ipk или tar (а не «%s»)\n' "$FORMAT" >&2; exit 2 ;; esac
case "$TAG" in latest|v*) ;; *) TAG="v$TAG" ;; esac

: > "$LOG"
log "bloom install.sh $(date '+%Y-%m-%d %H:%M:%S'); флаги: dry=$DRY arch=$ARCH_OPT format=$FORMAT version=$TAG mirror=$CUSTOM_MIRRORS local=$LOCAL proxy=${PROXY:+да}"

# --- система ----------------------------------------------------------------------------------------------------

[ "$(id -u 2>/dev/null || echo 0)" = 0 ] || die "запустите от root (по SSH: ssh root@192.168.1.1)"

# OpenWrt — пакет в системе. Entware (Keenetic и др.: прошивка своя, Bloom целиком в /opt, менеджер пакетов —
# /opt/bin/opkg) — так же различает их и сама программа.
OPKG=opkg
if [ -f /etc/openwrt_release ]; then
	PLATFORM=openwrt
	BIN=/usr/bin/bloom
	SHARE=/usr/share/bloom
	DATA=/etc/bloom
	INIT=/etc/init.d/bloom
	LOG_HINT="журнал: logread -e bloom"
elif [ -x /opt/bin/opkg ] && [ -d /opt/etc ]; then
	PLATFORM=entware
	BIN=/opt/sbin/bloom
	SHARE=/opt/share/bloom
	DATA=/opt/etc/bloom
	INIT=/opt/etc/init.d/S99bloom
	LOG_HINT="журнал: tail -50 /opt/var/log/bloom.log"
	OPKG=/opt/bin/opkg
	export PATH="/opt/sbin:/opt/bin:$PATH"
	WORK=/opt/tmp/bloom-install  # на накопителе: /tmp у Keenetic — небольшая оперативная память
else
	die "это не OpenWrt и не Entware. Bloom для роутеров работает на OpenWrt 22.03+, а на Keenetic и Asuswrt-Merlin —
  через Entware (на Keenetic: https://help.keenetic.com/hc/ru/articles/360021214160, на Merlin — через amtm)"
fi
# Asuswrt-Merlin (и форк gnuton): Entware на USB, свои скрипты прошивки — /jffs/scripts, настройки — nvram.
MERLIN=0
[ "$PLATFORM" = entware ] && [ -d /jffs ] && { [ -f /usr/sbin/helper.sh ] || [ -x /bin/nvram ]; } && MERLIN=1
MERLIN_HOOKS="firewall-start nat-start wan-event dnsmasq.postconf"

PM=""
if [ "$PLATFORM" = entware ]; then
	PM=opkg  # Entware: только его opkg
elif have apk && apk --version 2>/dev/null | grep -q 'apk-tools 3'; then
	PM=apk
elif have opkg; then
	PM=opkg
fi
pm_has() {
	case "$PM" in
		apk) apk info -e "$1" >/dev/null 2>&1 ;;
		opkg) "$OPKG" status "$1" 2>/dev/null | grep -q '^Status:.* installed' ;;
		*) return 1 ;;
	esac
}
pm_update() {
	case "$PM" in
		apk) apk update >> "$LOG" 2>&1 ;;
		opkg) "$OPKG" update >> "$LOG" 2>&1 ;;
	esac
}
pm_add() {
	case "$PM" in
		apk) apk add "$@" >> "$LOG" 2>&1 ;;
		opkg) "$OPKG" install "$@" >> "$LOG" 2>&1 ;;
	esac
}

pm_hint() {  # как поставить пакеты вручную — для сообщений
	case "$PM" in
		apk) echo "apk update && apk add $*" ;;
		opkg) echo "opkg update && opkg install $*" ;;
		*) echo "поставьте $*" ;;
	esac
}

# Asuswrt-Merlin: строка-вызов Bloom в хуках /jffs/scripts — сразу после #!/bin/sh (в конец нельзя: скрипт может
# закончиться на exit). Повторно не дописывается; remove — убрать строки (файл, где кроме них ничего, — целиком).
merlin_hooks() {  # install | remove
	for h in $MERLIN_HOOKS; do
		f=/jffs/scripts/$h
		if [ "$1" = remove ]; then
			[ -f "$f" ] && grep -q 'bloom/merlin-hook.sh' "$f" || continue
			sed -i '/bloom\/merlin-hook.sh/d' "$f"
			[ -z "$(grep -v '^#!' "$f" | tr -d ' \t\n')" ] && rm -f "$f"
			continue
		fi
		mkdir -p /jffs/scripts || return 1
		line="[ -x $SHARE/merlin-hook.sh ] && $SHARE/merlin-hook.sh $h \"\$@\" # Bloom"
		if ! grep -q 'bloom/merlin-hook.sh' "$f" 2>/dev/null; then
			if [ -s "$f" ]; then
				awk -v l="$line" 'NR == 1 && /^#!/ { print; print l; next } NR == 1 { print "#!/bin/sh"; print l } { print }' "$f" > "$f.bloom" &&
					cat "$f.bloom" > "$f" && rm -f "$f.bloom" || return 1
			else
				printf '#!/bin/sh\n%s\n' "$line" > "$f" || return 1
			fi
		fi
		chmod 755 "$f" || return 1
	done
	# Без «Enable JFFS custom scripts and configs» прошивка хуки не вызывает (amtm для Entware включает её сам).
	if [ "$(nvram get jffs2_scripts 2>/dev/null)" != 1 ]; then
		nvram set jffs2_scripts=1 && nvram commit && say "Включил в прошивке «JFFS custom scripts» (nvram jffs2_scripts=1) — без неё хуки Bloom не работают"
	fi
	return 0
}

# Вернуть обычный интернет (неудачная установка, удаление): restore.sh из новой или старой версии, а если их нет —
# то же самое здесь.
net_restore() {
	for script in "$SHARE/restore.sh" "$WORK/restore.sh"; do
		[ -f "$script" ] && { sh "$script" -q >> "$LOG" 2>&1; return 0; }
	done
	[ -f "$INIT" ] && "$INIT" stop >> "$LOG" 2>&1
	[ -x "$BIN" ] && "$BIN" cleanup >> "$LOG" 2>&1
	have nft && nft delete table inet bloom >/dev/null 2>&1
	for family in -4 -6; do
		n=0
		while [ $n -lt 32 ] && ip "$family" rule del fwmark 0xb1 lookup 177 >/dev/null 2>&1; do n=$((n + 1)); done
		ip "$family" route flush table 177 >/dev/null 2>&1
	done
	if ls /tmp/dnsmasq*.d/bloom.conf >/dev/null 2>&1; then
		rm -f /tmp/dnsmasq*.d/bloom.conf
		[ -x /etc/init.d/dnsmasq ] && /etc/init.d/dnsmasq restart >/dev/null 2>&1
	fi
}

# Модуль ядра есть: загружен, встроен, лежит файлом (в /lib/modules/<ядро> или его подкаталогах) — или то, что он даёт
# iptables, уже зарегистрировано. Keenetic встраивает модули в ядро без /sys/module и modules.builtin: о них знают
# только списки совпадений и целей в /proc/net.
has_kmod() {
	case "$1" in
		xt_TPROXY) ipt_has targets TPROXY && return 0 ;;
		xt_socket) ipt_has matches socket && return 0 ;;
		xt_set) ipt_has matches set && return 0 ;;
	esac
	kdir="/lib/modules/$(uname -r)"
	[ -d "/sys/module/$1" ] || grep -qs "^$1 " /proc/modules || [ -f "$kdir/$1.ko" ] ||
		grep -qs "/$1\.ko\$" "$kdir/modules.builtin" ||
		[ -n "$(find "$kdir" -name "$1.ko" 2>/dev/null | head -n 1)" ]
}
ipt_has() { grep -qsx "$2" "/proc/net/ip_tables_$1" "/proc/net/ip6_tables_$1"; }

# Порт панели: свой (bloom port — файл panel-port в настройках) или 8090.
panel_port_saved() {
	p=$(cat "$DATA/panel-port" 2>/dev/null)
	case "$p" in ''|*[!0-9]*) echo 8090 ;; *) echo "$p" ;; esac
}
# Где панель открыта сейчас: отметка работающей службы («порт pid»; свой порт занят — следующий), иначе — настройка.
panel_port_now() {
	p="" pid=""
	[ -f /tmp/bloom-panel-port ] && read -r p pid < /tmp/bloom-panel-port
	case "$p$pid" in
		''|*[!0-9]*) panel_port_saved ;;
		*) if [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = bloom ]; then echo "$p"; else panel_port_saved; fi ;;
	esac
}
# Кто слушает TCP-порт: «имя pid» («? 0» — занят, а чей, не видно); пусто — свободен. По /proc: netstat есть не везде.
port_owner() {
	inode=$(awk -v p=":$(printf '%04X' "$1")" 'FNR > 1 && $4 == "0A" && substr($2, length($2) - 4) == p && $10 != "0" {
		print $10; exit }' /proc/net/tcp /proc/net/tcp6 2>/dev/null)
	[ -n "$inode" ] || return 0
	pid=$(ls -l /proc/[0-9]*/fd 2>/dev/null | awk -v s="socket:[$inode]" '/^\/proc\// { split($0, a, "/"); p = a[3] } index($0, s) { print p; exit }')
	if [ -n "$pid" ]; then echo "$(cat "/proc/$pid/comm" 2>/dev/null || echo '?') $pid"; else echo "? 0"; fi
}
owner_text() { if [ "${1%% *}" = "?" ]; then echo "другой программой"; else echo "программой ${1%% *} (pid ${1##* })"; fi; }

# --- удаление ---------------------------------------------------------------------------------------------------

if [ "$UNINSTALL" = 1 ]; then
	if [ -f "$SHARE/uninstall.sh" ] || pm_has bloom || [ -e "$BIN" ] || [ -e "$INIT" ]; then
		if [ "$PURGE" = 1 ]; then q="Удалить Bloom вместе с настройками?"; else q="Удалить Bloom? Настройки останутся в $DATA."; fi
		[ "$DRY" = 1 ] && { say "Проверка (--dry-run): Bloom установлен, удаление пропускаю."; exit 0; }
		confirm "$q" || { say "Отменено."; exit 0; }
		if [ -f "$SHARE/uninstall.sh" ]; then
			if [ "$PURGE" = 1 ]; then sh "$SHARE/uninstall.sh" --purge; else sh "$SHARE/uninstall.sh"; fi
			exit $?
		fi
		# Скрипта удаления нет (повреждённая установка) — через менеджер пакетов и вручную.
		net_restore
		[ "$MERLIN" = 1 ] && merlin_hooks remove
		if [ "$PLATFORM" = entware ]; then
			rm -f /opt/sbin/bloom /opt/sbin/bloom-off /opt/etc/init.d/S99bloom /opt/etc/ndm/netfilter.d/90-bloom.sh \
				/opt/var/run/bloom.pid /opt/var/run/bloom-daemon.pid /opt/var/run/bloom.stopping
			rm -rf /opt/share/bloom /tmp/bloom
		else
			case "$PM" in apk) apk del bloom >> "$LOG" 2>&1 ;; opkg) opkg remove bloom >> "$LOG" 2>&1 ;; esac
			rm -f /usr/bin/bloom /usr/sbin/bloom-off /etc/init.d/bloom /etc/rc.d/S??bloom /etc/rc.d/K??bloom \
				/etc/hotplug.d/iface/90-bloom /etc/uci-defaults/99-bloom /lib/upgrade/keep.d/bloom \
				/usr/share/luci/menu.d/luci-app-bloom.json /usr/share/rpcd/acl.d/luci-app-bloom.json
			rm -rf /usr/share/bloom /www/luci-static/resources/view/bloom /tmp/bloom
		fi
		[ "$PURGE" = 1 ] && rm -rf "$DATA" "$DATA"-backup-*
		say "Bloom удалён."
	else
		net_restore
		if [ "$PURGE" = 1 ] && [ -n "$(ls -d "$DATA" "$DATA"-backup-* 2>/dev/null)" ]; then
			[ "$DRY" = 1 ] && { say "Проверка (--dry-run): Bloom не установлен, остались настройки в $DATA — удаление пропускаю."; exit 0; }
			confirm "Bloom не установлен. Удалить оставшиеся настройки ($DATA)?" || { say "Отменено."; exit 0; }
			rm -rf "$DATA" "$DATA"-backup-*
			say "Bloom не установлен; оставшиеся настройки удалены."
		else
			say "Bloom не установлен."
		fi
	fi
	exit 0
fi

if [ "$PLATFORM" = openwrt ]; then
	if [ ! -x /sbin/fw4 ] || ! have nft; then
		die "нужен OpenWrt 22.03 или новее (межсетевой экран fw4 и nftables), а здесь $(. /etc/openwrt_release; echo "$DISTRIB_DESCRIPTION")"
	fi
elif ! have nft; then
	# Keenetic: перехват — через iptables; модули ядра для него даёт компонент прошивки (программа грузит их сама).
	missing=""
	for m in xt_TPROXY xt_socket xt_set; do has_kmod "$m" || missing="$missing $m"; done
	[ -z "$missing" ] || die "нет модулей ядра для перехвата трафика:$missing. В веб-интерфейсе Keenetic: «Общие настройки» →
  «Изменить набор компонентов» → включите «Модули ядра подсистемы Netfilter» (для IPv6 — ещё «Протокол IPv6»),
  обновите прошивку с ними и запустите установку снова"
fi
if ! have sha256sum && [ "$PLATFORM" = entware ]; then
	say "Ставлю sha256sum для проверки файлов (coreutils-sha256sum)…"
	{ pm_update && pm_add coreutils-sha256sum; } >/dev/null 2>&1
fi
have sha256sum || die "нет sha256sum — без проверки контрольной суммы ставить нельзя"

# --- процессор --------------------------------------------------------------------------------------------------

# Название процессора у OpenWrt (aarch64_cortex-a53, mipsel_24kc, …) или у Entware (mipsel-3.4, aarch64-3.10) →
# наша сборка. Не подходит — CPU_PROBLEM.
DETECTED=""
CPU_PROBLEM=""
if [ "$PLATFORM" = entware ]; then
	CPU=$("$OPKG" print-architecture 2>/dev/null | awk '$2 != "all" && $2 != "noarch" { a = $2 } END { print a }')
	case "$CPU" in
		aarch64-*) DETECTED=aarch64 ;;
		mipsel-*) DETECTED=mipsel ;;
		mips-*) DETECTED=mips ;;
		# ARMv7 (Asuswrt-Merlin на Broadcom: armv7-3.2). Сборка своя, статическая — ABI Entware ей не важен, нужен
		# только блок плавающей точки VFPv3. Ядро 2.6 (armv7-2.6) программам на Rust уже не подходит.
		armv7-2.6) CPU_PROBLEM="ядро Linux $(uname -r) слишком старое (нужно 3.2 или новее) — у Merlin такие ядра у роутеров до 2015 года" ;;
		armv7*|armv7sf*)
			if grep -qwE 'vfpv3|vfpv3d16|vfpv4' /proc/cpuinfo 2>/dev/null; then DETECTED=armv7
			else CPU_PROBLEM="процессор ARM без блока плавающей точки (VFPv3) — $CPU — пока не поддерживается"; fi ;;
		*) CPU_PROBLEM="Entware для процессора ${CPU:-$(uname -m)} пока не поддерживается" ;;
	esac
else
	CPU=$(. /etc/openwrt_release 2>/dev/null; echo "$DISTRIB_ARCH")
	[ -z "$CPU" ] && [ "$PM" = apk ] && CPU=$(apk --print-arch 2>/dev/null)
	[ -z "$CPU" ] && [ "$PM" = opkg ] &&
		CPU=$(opkg print-architecture 2>/dev/null | awk '$2 != "all" && $2 != "noarch" { a = $2 } END { print a }')
fi
[ -z "$CPU" ] && CPU=$(uname -m)
[ "$PLATFORM" = entware ] || case "$CPU" in
	aarch64*|arm64) DETECTED=aarch64 ;;
	x86_64*|amd64) DETECTED=x86_64 ;;
	arm_cortex-a*|armv7*)
		# Сборка ARMv7 использует аппаратную плавающую точку (VFPv3) — без неё программа не запустится.
		case "$CPU" in
			*vfp*|*neon*) DETECTED=armv7 ;;
			*) if grep -qwE 'vfpv3|vfpv3d16|vfpv4' /proc/cpuinfo 2>/dev/null; then DETECTED=armv7
			   else CPU_PROBLEM="процессор ARM без блока плавающей точки (VFPv3) — $CPU — пока не поддерживается"; fi ;;
		esac ;;
	arm*) CPU_PROBLEM="процессор $CPU (ARMv5/ARMv6) не поддерживается — нужен ARMv7 или новее" ;;
	mips64*) CPU_PROBLEM="процессор MIPS64 ($CPU) пока не поддерживается" ;;
	mipsel*) DETECTED=mipsel ;;
	mips_*) DETECTED=mips ;;
	mips)
		# Порядок байт — по самой системе: 6-й байт ELF-заголовка busybox (1 — little endian, это mipsel).
		if [ "$(dd if=/bin/busybox bs=1 skip=5 count=1 2>/dev/null)" = "$(printf '\001')" ]; then DETECTED=mipsel; else DETECTED=mips; fi ;;
	riscv64*) DETECTED=riscv64 ;;
	i386*|i486*|i586*|i686*|x86) CPU_PROBLEM="32-битный x86 ($CPU) не поддерживается — нужен x86_64" ;;
	*) CPU_PROBLEM="процессор $CPU пока не поддерживается" ;;
esac
if [ -n "$ARCH_OPT" ]; then
	case " $ARCHS " in *" $ARCH_OPT "*) ;; *) die "--arch: есть сборки для $ARCHS (а не «${ARCH_OPT}»)" ;; esac
	ARCH=$ARCH_OPT
	[ "$ARCH" != "$DETECTED" ] && warn "выбран процессор $ARCH, а у роутера ${DETECTED:-$CPU} — программа может не запуститься"
else
	if [ -z "$DETECTED" ] && [ "$PLATFORM" = entware ]; then
		die "$CPU_PROBLEM. Для Entware есть сборки: mipsel-3.4 (Keenetic на MT7621 и др.), mips-3.4, aarch64-3.10, armv7-3.2 (Asuswrt-Merlin)."
	fi
	[ -n "$DETECTED" ] || die "$CPU_PROBLEM. Есть сборки для: ARM64 (aarch64), x86_64, ARMv7, MIPS (mipsel — MT7621, mips — Qualcomm), RISC-V 64."
	ARCH=$DETECTED
fi

# --- формат -----------------------------------------------------------------------------------------------------

if [ -n "$LOCAL" ]; then
	[ -f "$LOCAL" ] || die "нет файла $LOCAL"
	case "$LOCAL" in
		*.apk) LOCAL_FMT=apk ;;
		*.ipk) LOCAL_FMT=ipk ;;
		*.tar.gz|*.tgz) LOCAL_FMT=tar ;;
		*) die "$LOCAL: ожидается .apk, .ipk или .tar.gz" ;;
	esac
	[ "$FORMAT" != auto ] && [ "$FORMAT" != "$LOCAL_FMT" ] && die "--format $FORMAT, а файл $LOCAL — $LOCAL_FMT"
	FORMAT=$LOCAL_FMT
fi
if [ "$PLATFORM" = entware ]; then
	case "$FORMAT" in auto|tar) ;; *) die "на Entware Bloom ставится из архива .tar.gz (а не $FORMAT)" ;; esac
	FORMAT=tar
fi
case "$FORMAT" in
	auto) case "$PM" in apk) FMT=apk ;; opkg) FMT=ipk ;; *) FMT=tar ;; esac ;;
	apk) [ "$PM" = apk ] || die "пакеты .apk — для OpenWrt 25.12 и новее (apk-tools 3), здесь их не поставить; уберите --format или возьмите ipk/tar"; FMT=apk ;;
	ipk) [ "$PM" = opkg ] || die "пакеты .ipk — для OpenWrt 22.03–24.10 (opkg), здесь их не поставить; уберите --format или возьмите apk/tar"; FMT=ipk ;;
	tar) FMT=tar ;;
esac
ext_of() { case "$1" in tar) echo tar.gz ;; *) echo "$1" ;; esac; }

if [ "$PLATFORM" = entware ]; then
	OS_NAME="Entware ($(uname -s) $(uname -r))"
	if [ "$MERLIN" = 1 ]; then
		fw="$(nvram get productid 2>/dev/null) $(nvram get firmver 2>/dev/null).$(nvram get buildno 2>/dev/null)_$(nvram get extendno 2>/dev/null)"
		OS_NAME="Asuswrt-Merlin ${fw% _}, $OS_NAME"
	fi
	say "Роутер: $OS_NAME, процессор $CPU → сборка $ARCH, архив tar.gz в /opt"
else
	OS_NAME=$(. /etc/openwrt_release; echo "$DISTRIB_DESCRIPTION")
	say "Роутер: $OS_NAME, процессор $CPU → сборка $ARCH, формат $FMT"
fi

# --- проверки до загрузки ---------------------------------------------------------------------------------------

# Часы: без верного времени не работают ни HTTPS (загрузка), ни VPN (TLS, REALITY).
if [ "$(date +%Y)" -lt 2025 ] && [ "$PLATFORM" = entware ]; then
	warn "часы роутера показывают $(date '+%d.%m.%Y %H:%M') — время не синхронизировано. Без точного времени не работают
  ни загрузка по HTTPS, ни VPN. Включите синхронизацию времени в настройках роутера (Keenetic: «Общие настройки»)"
elif [ "$(date +%Y)" -lt 2025 ]; then
	warn "часы роутера показывают $(date '+%d.%m.%Y %H:%M') — время не синхронизировано. Без точного времени не работают
  ни загрузка по HTTPS, ни VPN. Включите синхронизацию: LuCI → Система → Система → «Синхронизация времени»,
  или командой: uci set system.ntp.enabled=1; uci commit system; /etc/init.d/sysntpd restart"
elif [ "$PLATFORM" = openwrt ] && [ "$(uci -q get system.ntp.enabled)" = 0 ]; then
	say "Подсказка: синхронизация времени выключена. Если часы собьются (например, после отключения питания), VPN не подключится —
  включите её: LuCI → Система → Система → «Синхронизация времени»."
fi

# Другие прокси и обходы блокировок, которые тоже перехватывают трафик (TPROXY) и DNS.
CONFLICTS=""
add_conflict() { case " $CONFLICTS " in *" $1 "*) ;; *) CONFLICTS="$CONFLICTS $1" ;; esac; }
for svc in podkop forkop passwall passwall2 ssclash openclash clash mihomo nikki tachyon homeproxy \
	sing-box xray v2raya shadowsocks-libev ssr-plus bypass zeroblock; do
	[ -x "/etc/init.d/$svc" ] && /etc/init.d/"$svc" running >/dev/null 2>&1 && add_conflict "$svc"
done
for proc in sing-box xray v2ray mihomo clash ss-redir tachyon tachyon-core; do
	pidof "$proc" >/dev/null 2>&1 && add_conflict "$proc"
done
TPROXY_TABLES=$(nft list ruleset 2>/dev/null |
	awk '/^table / { t = $2 " " $3 } /tproxy/ && t != "inet bloom" && !seen[t]++ { printf "%s%s", sep, t; sep = ", " }')
# iptables (Keenetic: XKeen, sing-box и др.): TPROXY не в наших цепочках BLOOM_*.
if have iptables-save &&
	iptables-save -t mangle 2>/dev/null | grep -- '-j TPROXY' | grep -qv '^-A BLOOM_'; then
	TPROXY_TABLES="${TPROXY_TABLES:+$TPROXY_TABLES, }iptables mangle"
fi
if [ -n "$CONFLICTS$TPROXY_TABLES" ]; then
	if [ "$PLATFORM" = entware ]; then stop_hint="/opt/etc/init.d/S<NN><имя> stop"; else stop_hint="/etc/init.d/<имя> stop && /etc/init.d/<имя> disable"; fi
	# XRAYUI (Merlin): его настройки Bloom перенесёт сам, и остановит его оттуда же.
	[ -x /jffs/scripts/xrayui ] && stop_hint="XRAYUI: после установки — панель Bloom, «Роутер → Перенос из XRAYUI» (перенести настройки и остановить его)
  или сейчас: /jffs/scripts/xrayui stop"
	warn "на роутере работает другой прокси или обход блокировок:${CONFLICTS:+$CONFLICTS}${TPROXY_TABLES:+ (перехват: $TPROXY_TABLES)}.
  Он тоже перехватывает трафик и DNS — вместе с Bloom интернет может пропасть. Лучше остановить его:
  $stop_hint"
	[ "$DRY" = 1 ] || confirm "Всё равно поставить Bloom?" || { say "Отменено."; exit 0; }
fi

# Порт панели (8090 или свой). Занят другой программой, не Bloom (например, torserv) — панель встанет на следующий
# свободный порт, его запомним в настройках ($DATA/panel-port).
PANEL_PORT=$(panel_port_saved)
NEW_PANEL_PORT=""
owner=$(port_owner "$PANEL_PORT")
if [ -n "$owner" ] && [ "${owner%% *}" != bloom ]; then
	p=$((PANEL_PORT + 1))
	while [ "$p" -le $((PANEL_PORT + 10)) ] && [ "$p" -le 65535 ]; do
		case " 12345 12346 12347 " in *" $p "*) ;; *) [ -z "$(port_owner "$p")" ] && { NEW_PANEL_PORT=$p; break; } ;; esac
		p=$((p + 1))
	done
	[ -n "$NEW_PANEL_PORT" ] || die "порт панели $PANEL_PORT занят $(owner_text "$owner"), и следующие десять тоже заняты.
  Освободите порт или выберите свой после установки: bloom port <номер>"
	warn "порт $PANEL_PORT занят $(owner_text "$owner") — панель Bloom будет на порту $NEW_PANEL_PORT
  (сменить потом: bloom port <номер>)"
fi

# Место. Для загрузки — /tmp (на OpenWrt это оперативная память; на Entware — /opt/tmp на накопителе): сам файл
# (~12 МБ) и программа из него для пробного запуска (~25 МБ).
free_kb() { df -k "$1" 2>/dev/null | awk 'END { print $(NF - 2) + 0 }'; }
if [ "$PLATFORM" = entware ]; then TMP_DIR=/opt; FLASH=/opt; else TMP_DIR=/tmp; fi
TMP_FREE=$(free_kb "$TMP_DIR")
[ "$TMP_FREE" -ge 16000 ] || die "мало свободного места в $TMP_DIR: $((TMP_FREE / 1024)) МБ, нужно хотя бы 16 МБ"
SMOKE=1
if [ "$TMP_FREE" -lt 42000 ]; then
	SMOKE=0
	warn "в $TMP_DIR свободно $((TMP_FREE / 1024)) МБ — пробный запуск до установки пропускаю, проверю после"
fi
if [ "$PLATFORM" = entware ]; then :; elif grep -q ' /overlay ' /proc/mounts; then FLASH=/overlay; else FLASH=/; fi
OLD_KB=0
[ -f "$BIN" ] && OLD_KB=$(du -k "$BIN" | awk '{ print $1 }')
FLASH_FREE=$(free_kb "$FLASH")
# Грубая проверка до загрузки (точная — по размеру из пакета, ниже): сборки для MIPS заметно меньше.
case "$ARCH" in mips|mipsel) MIN_KB=15000 ;; *) MIN_KB=22000 ;; esac
[ $((FLASH_FREE + OLD_KB)) -ge $MIN_KB ] ||
	die "мало места в $FLASH: свободно $((FLASH_FREE / 1024)) МБ, нужно около $((MIN_KB / 1000 + 2)) МБ"

# --- загрузка ---------------------------------------------------------------------------------------------------

rm -rf "$WORK"
mkdir -p "$WORK" || die "не создать $WORK"
trap 'cleanup_work' EXIT
trap 'cleanup_work; exit 1' INT TERM

DL=""
if [ -n "$PROXY" ]; then
	if have curl; then
		DL=curl
	else
		case "$PROXY" in
			http://*|https://*)
				export http_proxy="$PROXY" https_proxy="$PROXY"
				warn "curl нет — прокси передаю uclient-fetch/wget через http_proxy (для https-адресов надёжнее с curl: $(pm_hint curl))" ;;
			*) die "прокси $PROXY работает только через curl. Поставьте его ($(pm_hint curl)) или возьмите http-прокси" ;;
		esac
	fi
fi
if [ -z "$DL" ]; then
	if [ "$PLATFORM" = entware ]; then tools="curl wget uclient-fetch"; else tools="uclient-fetch wget curl"; fi
	for tool in $tools; do have "$tool" && { DL=$tool; break; }; done
fi
[ -n "$DL" ] || [ -n "$LOCAL" ] || die "нечем скачивать: нет ни uclient-fetch, ни wget, ни curl"

# Скачать url в файл; $3 — сколько секунд ждать соединения/ответа. При сетевой ошибке — ещё раз только по IPv4
# (частая беда: IPv6 у роутера есть, а до сайта по нему не дойти). Проверку сертификата не отключаем никогда.
RETRY_V4=""
[ -n "$(ip -6 route show default 2>/dev/null)" ] && RETRY_V4=-4  # без IPv6-маршрута повтор по IPv4 ничего не даст
fetch() {
	for v4 in "" $RETRY_V4; do
		case "$DL" in
			curl)
				# shellcheck disable=SC2086
				curl -fsSL $v4 --connect-timeout "$3" --speed-limit 2048 --speed-time 30 ${PROXY:+--proxy "$PROXY"} \
					-o "$2" "$1" >> "$LOG" 2>&1
				rc=$?
				[ $rc = 0 ] && return 0
				case $rc in 6|7|28|35|52|56) ;; *) return $rc ;; esac ;;  # только сетевые ошибки — повтор по IPv4
			uclient-fetch)
				# shellcheck disable=SC2086
				uclient-fetch -q $v4 -T "$3" -O "$2" "$1" >> "$LOG" 2>&1 && return 0 ;;
			wget)
				wget -q -T "$3" -O "$2" "$1" >> "$LOG" 2>&1 && return 0
				return 1 ;;
		esac
	done
	return 1
}

# Ответ зеркала может оказаться страницей с ошибкой вместо файла.
is_html() { dd if="$1" bs=1024 count=1 2>/dev/null | grep -qiE '<!doctype|<html|<head|error code:'; }
is_gzip() { [ "$(dd if="$1" bs=2 count=1 2>/dev/null)" = "$(printf '\037\213')" ]; }
magic_ok() {  # файл формат
	case "$2" in
		apk) [ "$(dd if="$1" bs=4 count=1 2>/dev/null)" = ADBd ] || is_gzip "$1" ;;  # apk v3 или v2
		ipk) is_gzip "$1" || [ "$(dd if="$1" bs=7 count=1 2>/dev/null)" = '!<arch>' ] ;;
		tar) is_gzip "$1" ;;
		sums) ! is_html "$1" && grep -qE '^[0-9a-f]{64}  ' "$1" &&
			! grep -vqE '^[0-9a-f]{64} [ *][A-Za-z0-9._+~-]+$' "$1" ;;  # каждая строка — «сумма  имя»
		sig) ! is_html "$1" && grep -q '^untrusted comment:' "$1" ;;
	esac
}

# Bloom уже стоит и VPN включён — качать через него (SOCKS ядра 127.0.0.1:12347, `bloom fetch -o`, с 0.1.0-beta.10):
# у многих провайдеров прямые соединения с GitHub и его зеркалами рвутся, а uclient-fetch и wget через SOCKS не умеют.
VPN_BIN=""
VPN_FAILED=0
if [ -z "$PROXY" ] && grep -qiE '^ *[0-9]+: 0100007F:303B 00000000:0000 0A' /proc/net/tcp 2>/dev/null; then
	for b in /usr/bin/bloom /opt/sbin/bloom; do
		[ -x "$b" ] && "$b" version 2>/dev/null | grep -q '^bloom ' && { VPN_BIN=$b; break; }
	done
fi

if [ "$TAG" = latest ]; then REL="https://github.com/$REPO/releases/latest/download"
else REL="https://github.com/$REPO/releases/download/$TAG"; fi
DIRECT_FAILED=0

# Откуда пробовать, по порядку. $1=sums: сначала github.com (контрольным суммам с зеркала верим меньше),
# иначе: свои зеркала (--mirror), github.com, зеркало, которое сработало в прошлый раз, остальные.
sources() {
	list=""
	add_src() { case " $list " in *" $1 "*) ;; *) list="$list $1" ;; esac; }
	[ -n "$VPN_BIN" ] && [ "$VPN_FAILED" = 0 ] && add_src vpn  # тот же github.com, только через VPN
	if [ "$1" = sums ]; then
		[ "$DIRECT_FAILED" = 1 ] || add_src direct
		for m in $CUSTOM_MIRRORS; do add_src "$m"; done
	else
		for m in $CUSTOM_MIRRORS; do add_src "$m"; done
		[ "$DIRECT_FAILED" = 1 ] || add_src direct
	fi
	last=$(cat "$LAST_MIRROR" 2>/dev/null)
	[ -n "$last" ] && add_src "$last"
	for m in $MIRRORS; do add_src "$m"; done
	echo "$list"
}
url_of() {  # источник файл
	case "$1" in direct|vpn) echo "$REL/$2" ;; *) echo "${1%/}/$REL/$2" ;; esac
}
fetch_src() {  # источник url файл секунд
	if [ "$1" = vpn ]; then
		BLOOM_SOCKS=127.0.0.1:12347 "$VPN_BIN" fetch "$2" -o "$3" >> "$LOG" 2>&1
	else
		fetch "$2" "$3" "$4"
	fi
}

# Скачать файл выпуска: перебор источников, проверка формата (и контрольной суммы, если задана $EXPECT).
# Результат: файл $2, источник в $SRC.
download() {  # имя файл вид(sums|sig|apk|ipk|tar) секунд
	SRC=""
	kind=$3
	order=sums
	[ "$kind" = sums ] || [ "$kind" = sig ] || order=pkg
	for src in $(sources "$order"); do
		url=$(url_of "$src" "$1")
		log "загрузка: $url"
		if fetch_src "$src" "$url" "$2.part" "$4" && [ -s "$2.part" ] && magic_ok "$2.part" "$kind"; then
			if [ -n "$EXPECT" ] && [ "$(sha256sum "$2.part" | cut -d' ' -f1)" != "$EXPECT" ]; then
				log "контрольная сумма не совпала: $url"
			else
				mv "$2.part" "$2"
				SRC=$src
				case "$src" in direct|vpn) ;; *) echo "$src" > "$LAST_MIRROR" ;; esac
				return 0
			fi
		else
			log "не скачалось или не тот файл: $url"
		fi
		rm -f "$2.part"
		[ "$src" = direct ] && DIRECT_FAILED=1
		[ "$src" = vpn ] && VPN_FAILED=1
	done
	return 1
}
src_name() {
	case "$1" in
		direct) echo github.com ;;
		vpn) echo "github.com через VPN Bloom" ;;
		*) echo "$1" | sed 's,^[a-z]*://,,; s,/*$,,' ;;
	esac
}

# Подпись SHA256SUMS (если в установщик вшит ключ).
check_signature() {  # SHA256SUMS SHA256SUMS.sig
	[ -n "$SIGN_KEY" ] || return 0
	[ -s "$2" ] || die "нет подписи SHA256SUMS.sig — без неё ставить нельзя"
	if ! have usign; then
		say "Ставлю usign для проверки подписи…"
		{ pm_update && pm_add usign; } || die "нет usign для проверки подписи ($(pm_hint usign))"
	fi
	printf 'untrusted comment: Bloom\n%s\n' "$SIGN_KEY" > "$WORK/key.pub"
	usign -V -q -p "$WORK/key.pub" -m "$1" -x "$2" >> "$LOG" 2>&1 ||
		die "подпись SHA256SUMS неверна — файлы подменены или повреждены, ставить нельзя"
	say "Подпись выпуска проверена."
}

pick_file() {  # формат → имя файла для нашего процессора из SHA256SUMS
	awk -v p="bloom-$ARCH-" -v s=".$(ext_of "$1")" '
		{ n = $2; sub(/^\*/, "", n) }
		substr(n, 1, length(p)) == p && substr(n, length(n) - length(s) + 1) == s { print n; exit }' "$WORK/SHA256SUMS"
}

if [ -n "$LOCAL" ]; then
	PKG=$LOCAL  # на месте, без копии: /tmp — это оперативная память
	magic_ok "$PKG" "$FMT" || die "$LOCAL — не пакет Bloom (повреждён или это страница с ошибкой)"
	SUMS="$(dirname "$LOCAL")/SHA256SUMS"
	if [ -f "$SUMS" ]; then
		cp "$SUMS" "$WORK/SHA256SUMS"
		[ -f "$SUMS.sig" ] && cp "$SUMS.sig" "$WORK/SHA256SUMS.sig"
		check_signature "$WORK/SHA256SUMS" "$WORK/SHA256SUMS.sig"
		want=$(awk -v f="$(basename "$LOCAL")" '{ n = $2; sub(/^\*/, "", n) } n == f { print $1; exit }' "$WORK/SHA256SUMS")
		[ -n "$want" ] || die "$(basename "$LOCAL") нет в $SUMS"
		[ "$(sha256sum "$PKG" | cut -d' ' -f1)" = "$want" ] || die "$LOCAL повреждён: контрольная сумма не совпадает с $SUMS"
		say "Файл: $LOCAL (контрольная сумма совпала)"
	else
		[ -n "$SIGN_KEY" ] && die "рядом с $LOCAL нет SHA256SUMS и SHA256SUMS.sig — без проверки подписи ставить нельзя"
		warn "рядом с $LOCAL нет SHA256SUMS — контрольную сумму не проверяю"
	fi
else
	say "Загрузка списка файлов выпуска ($TAG)…"
	EXPECT=""
	download SHA256SUMS "$WORK/SHA256SUMS" sums 10 ||
		die "не удалось скачать SHA256SUMS ни с github.com, ни с зеркал. Варианты: --proxy, --mirror, или скачайте файлы
  на компьютере и поставьте через --local (см. README)$([ "$PLATFORM" = entware ] && [ "$DL" != curl ] && printf '%s' ".
  Для HTTPS на Entware нужен curl: opkg update && opkg install curl")"
	case "$SRC" in direct|vpn) ;; *) say "github.com недоступен — контрольные суммы взяты с зеркала $(src_name "$SRC")" ;; esac
	if [ -n "$SIGN_KEY" ]; then
		download SHA256SUMS.sig "$WORK/SHA256SUMS.sig" sig 10 || die "не удалось скачать подпись SHA256SUMS.sig"
		check_signature "$WORK/SHA256SUMS" "$WORK/SHA256SUMS.sig"
	fi
	NAME=$(pick_file "$FMT")
	if [ -z "$NAME" ] && [ "$FORMAT" = auto ] && [ "$FMT" != tar ]; then
		NAME=$(pick_file tar)
		[ -n "$NAME" ] && { warn "пакета $FMT для $ARCH в выпуске нет — ставлю из архива tar.gz"; FMT=tar; }
	fi
	[ -n "$NAME" ] || die "для процессора $ARCH в выпуске $TAG сборки нет ($(ext_of "$FMT")) — скорее всего, она ещё в разработке"
	EXPECT=$(awk -v f="$NAME" '{ n = $2; sub(/^\*/, "", n) } n == f { print $1; exit }' "$WORK/SHA256SUMS")
	say "Загрузка ${NAME}…"
	PKG="$WORK/$NAME"
	download "$NAME" "$PKG" "$FMT" 20 ||
		die "не удалось скачать $NAME (или файл приходил повреждённым) — похоже, провайдер рвёт соединения с GitHub и
  зеркалами. Поставьте с компьютера: скачайте $NAME и SHA256SUMS со страницы выпуска
  https://github.com/$REPO/releases/$([ "$TAG" = latest ] && echo latest || echo "tag/$TAG"), положите на роутер в /tmp
  (например, scp -O $NAME SHA256SUMS root@192.168.1.1:/tmp/) и запустите: sh /tmp/install.sh --local /tmp/$NAME
  Ещё варианты: --proxy (свой прокси), --mirror (своё зеркало GitHub)"
	EXPECT=""
	say "Скачано с $(src_name "$SRC"), контрольная сумма совпала."
fi

# --- пробный запуск и размер ------------------------------------------------------------------------------------

# Программу из пакета — в /tmp и запустить «bloom version»: не тот процессор или битый файл видно до установки.
# Заодно берём restore.sh новой версии — на случай отката.
X="$WORK/x"
NEW_KB=""
extract_new() {  # $1 — путь внутри пакета
	mkdir -p "$X"
	case "$FMT" in
		tar) gzip -dc "$PKG" | tar -xf - -C "$X" "$1" ;;
		ipk) tar -xzOf "$PKG" ./data.tar.gz | tar -xzf - -C "$X" "./$1" ;;
		apk) [ -e "$X/$1" ] || apk extract --allow-untrusted --no-chown --destination "$X" "$PKG" ;;
	esac >> "$LOG" 2>&1
}
SKIP_SMOKE=0
[ -n "$LOCAL" ] && [ -n "$ARCH_OPT" ] && [ "$ARCH_OPT" != "$DETECTED" ] && SKIP_SMOKE=1
if [ "$SMOKE" = 1 ] && [ "$SKIP_SMOKE" = 0 ]; then
	extract_new usr/bin/bloom || die "не удалось распаковать $(basename "$PKG") — файл повреждён"
	[ "$FMT" = apk ] && NEW_KB=$(du -sk "$X" | awk '{ print $1 }')
	NEW_VERSION=$("$X/usr/bin/bloom" version 2>> "$LOG")
	case "$NEW_VERSION" in
		bloom\ *) say "Пробный запуск: $NEW_VERSION" ;;
		*) die "программа из $(basename "$PKG") не запускается на этом роутере ($CPU) — сборка не для этого процессора или файл повреждён" ;;
	esac
	extract_new usr/share/bloom/restore.sh && cp "$X/usr/share/bloom/restore.sh" "$WORK/restore.sh"
	rm -rf "$X"
elif [ "$SKIP_SMOKE" = 1 ]; then
	warn "сборка $ARCH на роутере ${DETECTED:-$CPU} — пробный запуск пропускаю"
fi

# Сколько займёт во флеш-памяти.
case "$FMT" in
	tar) NEW_KB=$(gzip -dc "$PKG" 2>/dev/null | tar -tvf - 2>/dev/null | awk '{ s += $3 } END { print int(s / 1024) + 1 }') ;;
	ipk) NEW_KB=$(tar -xzOf "$PKG" ./control.tar.gz 2>/dev/null | tar -xzOf - ./control 2>/dev/null |
		awk '/^Installed-Size:/ { print int($2 / 1024) + 1 }') ;;
esac
[ -n "$NEW_KB" ] || NEW_KB=$(( $(du -k "$PKG" | awk '{ print $1 }') * 23 / 10 ))
NEED_KB=$((NEW_KB + 1024))
FLASH_FREE=$(free_kb "$FLASH")
RM_OLD_BIN=0
if [ "$FLASH_FREE" -lt "$NEED_KB" ]; then
	[ $((FLASH_FREE + OLD_KB)) -ge "$NEED_KB" ] ||
		die "мало места во флеш-памяти: свободно $((FLASH_FREE / 1024)) МБ, нужно $((NEED_KB / 1024)) МБ"
	RM_OLD_BIN=1  # места хватит, если сначала убрать старую программу
fi

# --- что сейчас стоит -------------------------------------------------------------------------------------------

INSTALLED=none
if [ "$PLATFORM" = entware ]; then
	{ [ -e "$BIN" ] || [ -e "$INIT" ]; } && INSTALLED=entware
elif pm_has bloom; then
	INSTALLED=$PM
elif [ -e /usr/bin/bloom ] || [ -e /etc/init.d/bloom ]; then
	INSTALLED=files  # из архива или вернул sysupgrade: файлы есть, а в базе пакетов нет
fi
WAS_ENABLED=0
[ "$PLATFORM" = openwrt ] && [ -f /etc/init.d/bloom ] && /etc/init.d/bloom enabled 2>/dev/null && WAS_ENABLED=1

# Модули ядра для перехвата (TPROXY): в стандартных образах OpenWrt их нет. Уже стоят — интернет не нужен.
# На Entware модули даёт прошивка (проверены выше), а из Entware нужны iptables и ipset — если их ещё нигде нет
# (программа ищет их в /opt/sbin, /usr/sbin, /sbin), и ip с поддержкой правил маршрутизации.
KMODS=""
DEPS=""
if [ "$PLATFORM" = openwrt ]; then
	has_kmod nft_tproxy || KMODS="$KMODS kmod-nft-tproxy"
	has_kmod nft_socket || KMODS="$KMODS kmod-nft-socket"
elif ! have nft; then
	found() { for d in /opt/sbin /usr/sbin /sbin /usr/bin /bin; do [ -x "$d/$1" ] && return 0; done; return 1; }
	found iptables || found iptables-legacy || DEPS="$DEPS iptables"
	found ipset || DEPS="$DEPS ipset"
	ip rule list >/dev/null 2>&1 || DEPS="$DEPS ip-full"
fi
# Журнал службы — в системный (на Keenetic: «Диагностика → Журнал»): нужен logger, без него — файл в /opt/var/log.
SOFT_DEPS=""
# (logger не нужен: журнал службы на Entware — файл /opt/var/log/bloom.log.)

if [ "$DRY" = 1 ]; then
	say ""
	say "Проверка (--dry-run) прошла, ничего не изменено. Что было бы сделано:"
	[ -n "$KMODS" ] && say "  - поставить модули ядра:$KMODS"
	[ -n "$DEPS$SOFT_DEPS" ] && say "  - поставить из Entware:$DEPS${SOFT_DEPS:+ $SOFT_DEPS}"
	case "$INSTALLED" in
		apk|opkg) say "  - обновить Bloom (сейчас стоит пакетом $INSTALLED)" ;;
		files) say "  - заменить прежнюю установку из архива пакетом (настройки сохранятся)" ;;
		entware) say "  - обновить Bloom в /opt (настройки в $DATA сохранятся)" ;;
		none) say "  - поставить Bloom" ;;
	esac
	say "  - файл: $(basename "$PKG"), формат $FMT, займёт ~$((NEW_KB / 1024)) МБ (свободно $((FLASH_FREE / 1024)) МБ)"
	[ -n "$NEW_PANEL_PORT" ] && say "  - панель на порту $NEW_PANEL_PORT: $PANEL_PORT занят $(owner_text "$owner")"
	if [ "$MERLIN" = 1 ]; then
		say "  - программа: $BIN, служба: $INIT (запуск при загрузке — rc.unslung), хуки Merlin в /jffs/scripts: $MERLIN_HOOKS"
	elif [ "$PLATFORM" = entware ]; then
		say "  - программа: $BIN, служба: $INIT (запуск при загрузке — rc.unslung), хук Keenetic: /opt/etc/ndm/netfilter.d/90-bloom.sh"
	fi
	say "  - включить автозапуск и запустить службу"
	exit 0
fi

# --- установка: с этого места система меняется ------------------------------------------------------------------

save_panel_port() {
	[ -n "$NEW_PANEL_PORT" ] || return 0
	mkdir -p "$DATA" && echo "$NEW_PANEL_PORT" > "$DATA/panel-port" && log "порт панели: $NEW_PANEL_PORT"
}

if [ -n "$KMODS" ]; then
	say "Модули ядра для перехвата трафика:${KMODS}…"
	# shellcheck disable=SC2086
	if [ -z "$PM" ]; then
		warn "нет менеджера пакетов — поставьте$KMODS сами, иначе перехват не заработает"
	elif ! { pm_update && pm_add $KMODS; }; then
		warn "не удалось поставить$KMODS (нет доступа к репозиторию OpenWrt?). Bloom встанет, но перехват
  заработает только после них: $(pm_hint "${KMODS# }") && /etc/init.d/bloom restart"
	fi
fi

# Неудача после того, как старую версию остановили: вернуть обычный интернет и объяснить.
fail() {
	net_restore
	die "$1. Интернет на роутере работает напрямую (VPN выключен). Попробуйте ещё раз${2:+ или $2}"
}

# --- проверка новой версии и откат ------------------------------------------------------------------------------

service_running() {
	if [ "$PLATFORM" = entware ]; then [ "$("$INIT" status 2>/dev/null)" = running ]
	else /etc/init.d/bloom running >/dev/null 2>&1; fi
}
service_start() {
	# Запуски установщиком — не «падения по кругу»: без этого возвращённая версия поднялась бы в безопасном режиме.
	rm -f /tmp/bloom-starts
	if [ "$PLATFORM" = entware ]; then "$INIT" start >> "$LOG" 2>&1; else /etc/init.d/bloom start >> "$LOG" 2>&1; fi
}
service_stop() {
	[ -x "$INIT" ] && "$INIT" stop >> "$LOG" 2>&1  # перехват с Kill Switch при этом остаётся (bloom park)
}
# Панель слушает свой порт (по умолчанию 8090) — для версий без «bloom health».
panel_listens() {
	awk -v p=":$(printf '%04X' "$(panel_port_now)")" 'FNR > 1 && $4 == "0A" && substr($2, length($2) - 4) == p { f = 1 }
		END { exit !f }' /proc/net/tcp /proc/net/tcp6 2>/dev/null
}

# Служба поднялась: «bloom health» установленной программы (служба из этого файла запущена, панель открывается;
# с --vpn — и интернет через VPN есть). У версий без этой команды — проверка попроще. $1 — сколько секунд ждать.
# Причина неудачи — в HEALTH_REASON.
health_ok() {
	case "$("$BIN" version 2>/dev/null)" in
		bloom\ *) ;;
		*) HEALTH_REASON="программа не запускается"; return 1 ;;
	esac
	# shellcheck disable=SC2086
	out=$("$BIN" health --wait "$1" ${2:-} 2>&1)
	rc=$?
	log "bloom health --wait $1 ${2:-}: $rc $out"
	case "$rc" in
		0) return 0 ;;
		1) HEALTH_REASON=$(printf '%s\n' "$out" | tail -n 1); [ -n "$HEALTH_REASON" ] || HEALTH_REASON="служба не отвечает"; return 1 ;;
	esac
	# Нет команды health (прежние версии): служба запущена и панель слушает. Интернет через VPN так не проверить.
	[ -n "${2:-}" ] && return 0
	n=0
	while [ "$n" -lt "$1" ]; do
		service_running && panel_listens && return 0
		sleep 2
		n=$((n + 2))
	done
	if service_running; then HEALTH_REASON="панель не открывается"; else HEALTH_REASON="служба не запущена"; fi
	return 1
}

# Обновление поверх установленной версии: её программа — в сторонке, пока новая не поднимется (откат). VPN работал
# (служба запущена, VPN включён, сторож недавно отметил «интернет через VPN есть») — новая версия должна его поднять.
PREV=""
PREV_VERSION=""
VPN_WAS_OK=0
# На Entware — сначала на накопителе: /tmp у Keenetic — оперативная память, её мало.
if [ "$PLATFORM" = entware ]; then PREV_DIRS="/opt/tmp /tmp"; else PREV_DIRS=/tmp; fi
if [ "$INSTALLED" != none ] && [ -x "$BIN" ]; then
	PREV_VERSION=$("$BIN" version 2>/dev/null)
	case "$PREV_VERSION" in bloom\ *) ;; *) PREV_VERSION="" ;; esac
	if service_running && grep -qs '"wantOn"[[:space:]]*:[[:space:]]*true' "$DATA/selection.json" &&
		[ -n "$(find /tmp/bloom-healthy -mmin -5 2>/dev/null)" ]; then
		VPN_WAS_OK=1
	fi
	for dir in $PREV_DIRS; do rm -f "$dir/bloom.prev"; done
	if [ -z "$PREV_VERSION" ]; then
		log "прежняя программа не запускается — откатывать не на что"
	else
		for dir in $PREV_DIRS; do
			# /opt/tmp — тот же накопитель, куда потом распакуется новая версия: места нужно и на неё.
			room=$((OLD_KB + 4096))
			[ "$dir" = /opt/tmp ] && room=$((OLD_KB + ${NEW_KB:-0} + 8192))
			[ "$(free_kb "$dir")" -ge "$room" ] || continue
			cp "$BIN" "$dir/bloom.prev" 2>> "$LOG" && { PREV="$dir/bloom.prev"; break; }
			rm -f "$dir/bloom.prev"
		done
		[ -n "$PREV" ] || log "мало места для копии прежней версии ($PREV_DIRS) — без отката"
	fi
	log "откат: ${PREV:-нет} ($PREV_VERSION), VPN работал: $VPN_WAS_OK"
fi
rm -f /tmp/bloom-healthy  # отметку сторожа должна поставить уже новая версия

# Новая версия не поднялась: вернуть прежнюю программу (обновление) или обычный интернет (новая установка).
rollback() {  # $1 — причина
	if [ -z "$PREV" ]; then
		[ "$INSTALLED" = none ] && fail "служба Bloom не запустилась ($1; $LOG_HINT)"
		fail "новая версия не запустилась ($1; $LOG_HINT), а копии прежней нет"
	fi
	say "Новая версия не запустилась ($1) — возвращаю прежнюю…"
	service_stop
	{ cp "$PREV" "$BIN.new" && chmod 755 "$BIN.new" && mv -f "$BIN.new" "$BIN"; } >> "$LOG" 2>&1 ||
		{ rm -f "$BIN.new" "$BIN"; cp "$PREV" "$BIN" && chmod 755 "$BIN"; } >> "$LOG" 2>&1
	service_start
	old=$(printf '%s' "$PREV_VERSION" | awk '{ print $2 }')
	if ! health_ok 60; then
		rm -f "$PREV"
		fail "новая версия не запустилась ($1), а прежняя $old после возврата — тоже ($HEALTH_REASON; $LOG_HINT)"
	fi
	rm -f "$PREV"
	case "$FMT" in
		apk|ipk) note="менеджер пакетов считает установленной новую версию, работает прежняя программа" ;;
		*) note="остальные файлы Bloom — от новой версии, программа — прежняя" ;;
	esac
	die "новая версия не запустилась ($1) — вернул прошлую $old, она работает.
  ($note.) Повторите установку позже или поставьте прежнюю: sh install.sh --version v$old"
}
verify_new() {
	health_ok 60 || rollback "$HEALTH_REASON"
	if [ "$VPN_WAS_OK" = 1 ]; then
		say "Проверяю интернет через VPN (до 2 минут)…"
		health_ok 120 --vpn || rollback "$HEALTH_REASON"
	fi
	rm -f "$PREV"
}

# Entware: зависимости, файлы в /opt, служба S99bloom и хук Keenetic (на Merlin — хуки /jffs/scripts).
lan_ip_entware() {
	for i in $(echo "${BLOOM_LAN:-br0 br-lan}" | tr ',' ' '); do
		a=$(ip -4 -o addr show dev "$i" 2>/dev/null | awk '{ print $4; exit }' | cut -d/ -f1)
		[ -n "$a" ] && { echo "$a"; return; }
	done
	echo 192.168.1.1
}
entware_copy() {
	E="$X/usr/share/bloom/entware"
	mkdir -p /opt/sbin "$SHARE" /opt/etc/init.d "$DATA" /opt/var/run /opt/var/log || return 1
	[ "$MERLIN" = 1 ] || mkdir -p /opt/etc/ndm/netfilter.d || return 1
	# Переносом, а не копией: распаковано на тот же /opt — второй копии программы (23 МБ) место не нужно.
	mv -f "$X/usr/bin/bloom" "$BIN.new" && chmod 755 "$BIN.new" && mv -f "$BIN.new" "$BIN" || return 1
	for f in geoip.dat geosite.dat arch restore.sh uninstall.sh; do
		[ -f "$X/usr/share/bloom/$f" ] || continue
		mv -f "$X/usr/share/bloom/$f" "$SHARE/$f" || return 1
	done
	cp "$E/S99bloom" "$INIT" && chmod 755 "$INIT" || return 1
	if [ "$MERLIN" = 1 ]; then
		cp "$E/merlin-hook.sh" "$SHARE/merlin-hook.sh" && chmod 755 "$SHARE/merlin-hook.sh" || return 1
		merlin_hooks install || return 1
	else
		cp "$E/netfilter.sh" /opt/etc/ndm/netfilter.d/90-bloom.sh && chmod 755 /opt/etc/ndm/netfilter.d/90-bloom.sh || return 1
	fi
	cp "$E/bloom-off" /opt/sbin/bloom-off && chmod 755 /opt/sbin/bloom-off || return 1
	chmod 700 "$DATA"
}
# Не записалось (кончилось место): обновление — вернуть прежнюю программу, чтобы роутер не остался без Bloom.
entware_failed() {  # $1 — что не вышло
	rm -rf "$X" "$BIN.new"
	if [ -n "$PREV" ] && { [ ! -s "$BIN" ] || ! "$BIN" version >/dev/null 2>&1; }; then
		{ rm -f "$BIN"; cp "$PREV" "$BIN" && chmod 755 "$BIN"; } >> "$LOG" 2>&1 && service_start &&
			die "$1 (мало места на накопителе) — вернул прежнюю версию, она работает. Освободите место и повторите"
	fi
	fail "$1 (мало места на накопителе?)"
}
if [ "$PLATFORM" = entware ]; then
	if [ -n "$DEPS" ]; then
		say "Ставлю из Entware:${DEPS}…"
		# Сервер Entware временами отвечает ошибкой (503) — ещё две попытки.
		try=1
		# shellcheck disable=SC2086
		until { pm_update && pm_add $DEPS; }; do
			[ "$try" -ge 3 ] && die "не удалось поставить$DEPS из Entware (журнал: $LOG). Вручную: opkg update && opkg install$DEPS"
			try=$((try + 1))
			log "Entware: попытка $try"
			sleep 5
		done
	fi
	if [ -n "$SOFT_DEPS" ]; then
		[ -n "$DEPS" ] || pm_update
		pm_add $SOFT_DEPS || log "logger не поставился — журнал службы будет в /opt/var/log/bloom.log"
	fi
	say "Установка…"
	service_stop
	X="$WORK/x"
	rm -rf "$X" && mkdir -p "$X"
	# Места впритык — старую программу убрать до распаковки (копия для отката — в $PREV).
	[ "$RM_OLD_BIN" = 1 ] && rm -f "$BIN"
	{ gzip -dc "$PKG" | tar -xf - -C "$X"; } >> "$LOG" 2>&1 && [ -s "$X/usr/bin/bloom" ] ||
		entware_failed "не удалось распаковать архив"
	entware_copy >> "$LOG" 2>&1 || entware_failed "не удалось записать файлы в /opt"

	save_panel_port
	rm -rf "$X"
	[ -n "$LOCAL" ] || rm -f "$PKG"
	if grep -qs '^ENABLED=no' "$DATA/service.conf"; then
		warn "служба выключена (ENABLED=no в $DATA/service.conf) — не запускаю"
	else
		service_start
		verify_new
	fi
	rm -f "$PREV"
	VERSION_NOW=$("$BIN" version 2>/dev/null)
	[ -n "$VERSION_NOW" ] || fail "программа не запускается"
	say ""
	say "Готово: $VERSION_NOW (Entware, $BIN)"
	say "Панель Bloom: http://$(lan_ip_entware):$(panel_port_now)"
	if [ ! -s "$DATA/panel-password" ]; then
		say ""
		say "ВАЖНО: задайте свой пароль панели:"
		say "  bloom passwd"
		if [ "$MERLIN" = 1 ]; then
			say "Без него вход в панель — по паролю администратора роутера (как в веб-интерфейсе ASUS)."
		else
			say "Без него вход в панель — по паролю root Entware (на Keenetic по умолчанию — общеизвестный «keenetic»),"
			say "а если его нет — панель открыта всем в домашней сети."
		fi
		say ""
	fi
	say "Аварийно вернуть обычный интернет: bloom-off"
	say "Остановить / запустить: $INIT stop | start"
	say "Удалить: sh $SHARE/uninstall.sh"
	exit 0
fi

say "Установка…"
service_stop
save_panel_port  # до пакета: его postinst сразу запускает службу

# Файлы прежней установки не из пакета (архив или возвращённые sysupgrade): менеджер пакетов не стал бы их
# перезаписывать (opkg — отказ, apk — копии .apk-new). Убираем, настройки в /etc/bloom не трогаем.
remove_loose_files() {
	[ -f /etc/init.d/bloom ] && /etc/init.d/bloom disable >/dev/null 2>&1
	rm -f /usr/bin/bloom /usr/sbin/bloom-off /etc/init.d/bloom /etc/hotplug.d/iface/90-bloom \
		/etc/uci-defaults/99-bloom /lib/upgrade/keep.d/bloom \
		/usr/share/luci/menu.d/luci-app-bloom.json /usr/share/rpcd/acl.d/luci-app-bloom.json
	rm -rf /usr/share/bloom /www/luci-static/resources/view/bloom
}

# Удалить пакет, не выключая VPN в настройках (это сделал бы его prerm: restore.sh ставит wantOn=false).
pm_remove_keep_settings() {
	cp /etc/bloom/selection.json "$WORK/selection.json" 2>/dev/null
	case "$INSTALLED" in apk) apk del bloom >> "$LOG" 2>&1 ;; opkg) opkg remove bloom >> "$LOG" 2>&1 ;; esac
	[ -f "$WORK/selection.json" ] && cp "$WORK/selection.json" /etc/bloom/selection.json
	INSTALLED=none
}

case "$FMT" in
	apk|ipk)
		[ "$INSTALLED" = files ] && remove_loose_files
		[ "$RM_OLD_BIN" = 1 ] && rm -f /usr/bin/bloom
		# Пакет числится, но файлы повреждены или удалены: та же версия у apk — «ничего не делать», поэтому сначала
		# удаляем пакет (ремонт). У opkg та же версия переставляется всегда — см. ниже.
		if [ "$INSTALLED" = apk ]; then
			for f in /usr/bin/bloom /etc/init.d/bloom /usr/share/bloom/restore.sh; do
				[ -s "$f" ] || { log "нет $f — переустанавливаю пакет начисто"; pm_remove_keep_settings; break; }
			done
		fi
		if [ "$FMT" = apk ]; then
			# Без сети и списков пакетов: зависимостей у пакета нет. Подписи нет — --allow-untrusted.
			apk add --allow-untrusted --no-network "$PKG" >> "$LOG" 2>&1 ||
				fail "apk не смог поставить пакет" "--format tar"
			# Пакет той же версии apk «уже стоит» и не трогает файлы, а программа другая (заменена вручную) — ставим
			# пакет начисто.
			if [ "$INSTALLED" = apk ] && [ "$("$BIN" version 2>/dev/null)" != "$NEW_VERSION" ]; then
				log "после apk add программа не та ($("$BIN" version 2>/dev/null)) — переустанавливаю пакет начисто"
				pm_remove_keep_settings
				apk add --allow-untrusted --no-network "$PKG" >> "$LOG" 2>&1 ||
					fail "apk не смог поставить пакет" "--format tar"
			fi
		else
			# Та же версия: opkg --force-reinstall удаляет пакет целиком (его prerm выключил бы VPN), поэтому удаляем
			# сами, сохранив настройки, и ставим заново. Более старая версия (--version) — откат разрешён.
			if [ "$INSTALLED" = opkg ]; then
				old_ver=$(opkg status bloom 2>/dev/null | awk '/^Version:/ { print $2 }')
				new_ver=$(tar -xzOf "$PKG" ./control.tar.gz 2>/dev/null | tar -xzOf - ./control 2>/dev/null |
					awk '/^Version:/ { print $2 }')
				[ -n "$old_ver" ] && [ "$old_ver" = "$new_ver" ] && pm_remove_keep_settings
			fi
			opkg install --force-downgrade --force-overwrite "$PKG" >> "$LOG" 2>&1 ||
				fail "opkg не смог поставить пакет" "--format tar"
		fi ;;
	tar)
		# Переход с пакета на архив.
		[ "$INSTALLED" = apk ] || [ "$INSTALLED" = opkg ] && pm_remove_keep_settings
		[ "$RM_OLD_BIN" = 1 ] && rm -f /usr/bin/bloom
		tar -xzf "$PKG" -C / >> "$LOG" 2>&1 || fail "не удалось распаковать архив (мало места?)"
		rm -rf /usr/share/bloom/entware  # служба и хук для Entware — OpenWrt они не нужны
		mkdir -p /etc/bloom
		echo "$(. /etc/openwrt_release; echo "$DISTRIB_REVISION") $(uname -r)" > /etc/bloom/.firmware
		rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
		/etc/init.d/rpcd reload >/dev/null 2>&1 ;;
esac
[ -n "$LOCAL" ] || rm -f "$PKG"

# Установка — явное желание пользоваться: автозапуск включён, служба запущена.
/etc/init.d/bloom enable >> "$LOG" 2>&1
service_start
verify_new
VERSION_NOW=$(/usr/bin/bloom version 2>/dev/null)
[ -n "$VERSION_NOW" ] || fail "программа не запускается (logread -e bloom)"
[ "$WAS_ENABLED" = 0 ] && [ "$INSTALLED" != none ] && log "автозапуск был выключен — включил заново"

LAN_IP=$(uci -q get network.lan.ipaddr | cut -d/ -f1)
say ""
say "Готово: $VERSION_NOW ($(case "$FMT" in apk) echo "пакет apk" ;; ipk) echo "пакет ipk" ;; *) echo "из архива" ;; esac))"
say "Панель Bloom: http://${LAN_IP:-192.168.1.1}:$(panel_port_now) (вход — пароль root роутера)"
say "Аварийно вернуть обычный интернет: bloom-off"
say "Удалить: sh /usr/share/bloom/uninstall.sh"
exit 0
