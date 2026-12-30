#!/bin/sh
# Removes only plugin files; never removes users or backups.
set -eu
[ "$(id -u)" = 0 ] || { echo 'Run as root on OpenWrt.' >&2; exit 1; }
rm -f /usr/libexec/xiaoya-users-backend \
 /usr/libexec/rpcd/luci.xiaoya.users \
 /www/luci-static/resources/view/xiaoya/users.js \
 /usr/share/luci/menu.d/luci-app-xiaoya-users.json \
 /usr/share/rpcd/acl.d/luci-app-xiaoya-users.json \
 /lib/upgrade/keep.d/luci-app-xiaoya-users
# Keep private snapshots, including on sysupgrade.
mkdir -p /lib/upgrade/keep.d
printf '/root/xiaoya-user-manager/\n' >/lib/upgrade/keep.d/xiaoya-user-backups
/etc/init.d/rpcd reload
rm -f /tmp/luci-indexcache.*.json
echo 'Uninstalled. Users and private backups were retained.'
