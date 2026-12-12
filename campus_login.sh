#!/bin/sh

LOCK_FILE="/tmp/portal_keepalive.lock"
STAMP_FILE="/tmp/portal_keepalive.last"
LOG_TAG="portal-keepalive"

PING_IP="223.5.5.5"
PROBE_URL="http://connect.rom.miui.com/generate_204"
COOLDOWN_SEC=30

AUTH_USER="19080553294"
AUTH_PASS="060785"
WLAN_AC_NAME="HE-QHD-KFQSNL-BAS-5.MAN.NE40E"
WLAN_AC_IP="27.129.40.11"
PUBLIC_IP="172.17.32.18"

log_msg() {
    command -v logger >/dev/null 2>&1 && logger -t "$LOG_TAG" "$1"
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$LOG_TAG" "$1"
}

get_wan_ip() {
  local line token prev="" dev="" next_is_addr=0 ip=""
  while IFS= read -r line; do
    prev=""
    for token in $line; do
      if [ "$prev" = "dev" ]; then
        dev="$token"
        break
      fi
      prev="$token"
    done
    [ -n "$dev" ] && break
  done <<EOT
$(ip -4 route show default 2>/dev/null)
EOT

  [ -z "$dev" ] && dev="wan"

  while IFS= read -r line; do
    next_is_addr=0
    for token in $line; do
      if [ "$next_is_addr" -eq 1 ]; then
        ip="${token%%/*}"
        break 2
      fi
      if [ "$token" = "inet" ]; then
        next_is_addr=1
      fi
    done
  done <<EOT
$(ip -4 -o addr show dev "$dev" scope global 2>/dev/null)
EOT

  printf '%s\n' "$ip"
}

check_online() {
    ping -c 1 -W 2 "$PING_IP" >/dev/null 2>&1 || return 1
    code="$(/usr/bin/curl -s -o /dev/null -w '%{http_code}' --connect-timeout 4 --max-time 6 "$PROBE_URL" 2>/dev/null)"
    [ "$code" = "204" ]
}

do_login() {
    wan_ip="$1"
    resp="$(/usr/bin/curl -sS --connect-timeout 5 --max-time 10 --insecure \
        "http://124.236.57.170:8080/login" \
        -H 'Accept: */*' \
        -H 'Accept-Language: zh-CN,zh;q=0.9,en;q=0.8,en-GB;q=0.7,en-US;q=0.6' \
        -H 'Connection: keep-alive' \
        -H 'Content-Type: application/x-www-form-urlencoded; charset=UTF-8' \
        -b "username=${AUTH_USER}; password=${AUTH_PASS}" \
        -H 'Origin: http://124.236.57.170:8080' \
        -H "Referer: http://124.236.57.170:8080/index?wlanuserip=${wan_ip}&wlanacname=${WLAN_AC_NAME}&wlanacip=${WLAN_AC_IP}" \
        -H 'User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36 Edg/158.0.0.0' \
        -H 'X-Requested-With: XMLHttpRequest' \
        --data-raw "username=${AUTH_USER}&password=${AUTH_PASS}&userip=${wan_ip}&publicIP=${PUBLIC_IP}&wlanAcIp=${WLAN_AC_IP}&deviceType=pc" 2>&1)"
    rc=$?
    [ -n "$resp" ] && log_msg "������Ӧ: $resp"
    return "$rc"
}

LOCK_DIR="/tmp/portal_keepalive.lockdir"
mkdir "$LOCK_DIR" 2>/dev/null || exit 0
trap 'rmdir "$LOCK_DIR" 2>/dev/null' EXIT

if check_online; then
    exit 0
fi

wan_ip="$(get_wan_ip)"
if [ -z "$wan_ip" ]; then
    log_msg "WAN IP Ϊ�գ�������֤�ȴ�����/DHCP"
    exit 0
fi

last_ts=0
now_ts="$(date +%s)"
if [ -f "$STAMP_FILE" ]; then
    last_ts="$(cat "$STAMP_FILE" 2>/dev/null || echo 0)"
    case "$last_ts" in
        ''|*[!0-9]*) last_ts=0 ;;
    esac
    if [ $((now_ts - last_ts)) -lt "$COOLDOWN_SEC" ]; then
        exit 0
    fi
fi

printf '%s\n' "$now_ts" >"$STAMP_FILE"
log_msg "��⵽����δͨ��ʹ�� WAN IP ($wan_ip) ���� Portal ��¼"

if do_login "$wan_ip"; then
    sleep 3
    if check_online; then
        log_msg "Portal ��¼�ɹ��������ѻָ�"
    else
        log_msg "���ύ��¼���󣬵�������δ�ָ��������Ϸ�������Ӧ�Ų�"
    fi
else
    log_msg "��¼����ִ��ʧ��"
fi
