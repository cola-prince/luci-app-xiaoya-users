#!/bin/sh
# Install the source package on OpenWrt. Never downloads code or recreates Xiaoya.
set -eu
[ "$(id -u)" = 0 ] || { echo 'Run as root on OpenWrt.' >&2; exit 1; }
if command -v opkg >/dev/null && opkg status luci-app-xiaoya-users 2>/dev/null | grep -q '^Status: .* installed$'; then
 echo 'Plugin is managed by opkg; use opkg install/remove instead.' >&2
 exit 1
fi
[ -d /www/luci-static/resources ] && [ -x /etc/init.d/rpcd ] || { echo 'LuCI/rpcd is required.' >&2; exit 1; }
cd "$(dirname "$0")"
for cmd in docker flock jsonfilter; do
 command -v "$cmd" >/dev/null || { echo "Missing host command: $cmd" >&2; exit 1; }
done
[ "$(docker inspect xiaoya --format '{{.State.Running}}' 2>/dev/null)" = true ] || { echo 'A running container named xiaoya is required.' >&2; exit 1; }
docker exec xiaoya sh -c 'command -v jq >/dev/null && command -v sqlite3 >/dev/null && command -v curl >/dev/null && test -r /opt/alist/data/data.db' || { echo 'Required Xiaoya dependencies/database not found.' >&2; exit 1; }
put() {
 [ -f "$1" ] || { echo "Missing source: $1" >&2; exit 1; }
 mkdir -p "$(dirname "$2")"
 tmp=$(mktemp "$2.tmp.XXXXXX")
 if ! { cp "$1" "$tmp" && chmod "$3" "$tmp" && mv -f "$tmp" "$2"; }; then
  rm -f "$tmp"
  return 1
 fi
}
# Fixed allowlist: no account database or backup is copied.
put root/usr/libexec/xiaoya-users-backend /usr/libexec/xiaoya-users-backend 700
put root/usr/libexec/rpcd/luci.xiaoya.users /usr/libexec/rpcd/luci.xiaoya.users 755
put htdocs/luci-static/resources/view/xiaoya/users.js /www/luci-static/resources/view/xiaoya/users.js 644
put root/usr/share/luci/menu.d/luci-app-xiaoya-users.json /usr/share/luci/menu.d/luci-app-xiaoya-users.json 644
put root/usr/share/rpcd/acl.d/luci-app-xiaoya-users.json /usr/share/rpcd/acl.d/luci-app-xiaoya-users.json 644
put root/lib/upgrade/keep.d/luci-app-xiaoya-users /lib/upgrade/keep.d/luci-app-xiaoya-users 644
/etc/init.d/rpcd reload
rm -f /tmp/luci-indexcache.*.json
echo 'Installed. Reopen LuCI > Services > 小雅账号管理.'
echo 'Xiaoya was not restarted. User backups remain local.'
