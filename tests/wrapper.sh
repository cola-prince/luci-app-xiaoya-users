#!/bin/sh
# Tests backup-before-mutation, post-backup warning, and lock contention.
# Replace fixed paths only on a temporary test copy; use no real Docker daemon.
set -eu
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
export TEST_WORK="$work"
mkdir -p "$work/bin"
source_file="$(dirname "$0")/../root/usr/libexec/rpcd/luci.xiaoya.users"
sed -e "s|/var/lock/xiaoya-users.lock|$work/lock|g" -e "s|/usr/libexec/xiaoya-users-backend|$work/helper|g" -e "s|/root/xiaoya-user-manager|$work/store|g" "$source_file" >"$work/wrapper"
chmod 700 "$work/wrapper"
printf '# mock helper\n' >"$work/helper"
cat >"$work/bin/docker" <<'MOCK'
#!/bin/sh
set -eu
case "$1:$2" in
 inspect:xiaoya) echo true;;
 exec:xiaoya)
  if [ -e "$TEST_WORK/pre_fail" ] || { [ -e "$TEST_WORK/post_fail" ] && [ -e "$TEST_WORK/mutated" ]; }; then exit 1; fi
  printf '%s\n' "-- synthetic snapshot";;
 exec:-i)
  cat >/dev/null
  touch "$TEST_WORK/mutated"
  printf '%s\n' '{"ok":true}';;
 *) exit 1;;
esac
MOCK
cat >"$work/bin/jsonfilter" <<'MOCK'
#!/bin/sh
set -eu
[ "$1" = "-s" ]
printf '%s' "$2" | jq -r '.ok'
MOCK
chmod 700 "$work/bin/"*
export PATH="$work/bin:$PATH"
call() { printf '{}' | "$work/wrapper" call "$1"; }
expect() { printf '%s' "$1" | jq -e "$2" >/dev/null; }
touch "$work/pre_fail"
expect "$(call create)" '.error=="backup_failed"'
[ ! -e "$work/mutated" ]
rm "$work/pre_fail"
expect "$(call create)" '.ok==true'
[ -e "$work/mutated" ]
[ "$(find "$work/store/backups" -name '*.sql' | wc -l)" -eq 2 ]
for file in "$work/store/backups/"*.sql; do [ "$(stat -c %a "$file")" = 600 ]; done
[ "$(stat -c %a "$work/store/backups")" = 700 ]
rm "$work/mutated"
touch "$work/post_fail"
expect "$(call reset_password)" '.ok==true and .warning=="post_backup_failed"'
[ -e "$work/mutated" ]
rm "$work/mutated"
exec 8>"$work/lock"
flock -n 8
expect "$(call set_disabled)" '.error=="busy"'
[ ! -e "$work/mutated" ]
echo 'Wrapper regression tests passed.'
