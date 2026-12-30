#!/bin/sh
# Safe regression tests: a synthetic DB and fake HTTP client in a temp directory.
# No Docker connection, real Xiaoya DB, or credentials needed.
set -eu
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
export TEST_WORK="$work"
source_file="$(dirname "$0")/../root/usr/libexec/xiaoya-users-backend"
sed "s|^db=/opt/alist/data/data.db$|db=$work/test.db|" "$source_file" >"$work/helper"
chmod 700 "$work/helper"
sqlite3 "$work/test.db" <<'SQL'
CREATE TABLE x_setting_items(key TEXT, value TEXT);
INSERT INTO x_setting_items VALUES ('token','synthetic-test-token');
CREATE TABLE x_users(id INTEGER, otp_secret TEXT, github_id INTEGER, sso_id TEXT);
INSERT INTO x_users VALUES (1,'',0,''),(2,'',0,''),(3,'',0,''),(4,'',0,''),(5,'mock-otp',0,''),(6,'',42,''),(7,'',0,'mock-sso');
SQL
cat >"$work/curl" <<'MOCK'
#!/bin/sh
set -eu
[ "$1" = "-q" ]
proxy=no
header=
for arg in "$@"; do
 case "$arg" in
 --noproxy) proxy=next;;
 '*') [ "$proxy" = next ] && proxy=yes;;
 @/*) header="$arg";;
 http://127.0.0.1:5244/*) url="$arg";;
 esac
done
[ "$proxy" = yes ] && [ -n "$header" ]
[ "$(stat -c %a "${header#@}")" = 600 ]
case "$url" in
 */api/admin/user/list*)
  printf '%s\n' '{"code":200,"data":{"total":7,"content":[{"id":1,"username":"admin","role":2,"password":"dummy-hash"},{"id":2,"username":"guest","role":1},{"id":3,"username":"dav","role":0},{"id":4,"username":"normal","role":0,"disabled":false,"base_path":"/","permission":256},{"id":5,"username":"mfa","role":0},{"id":6,"username":"github","role":0},{"id":7,"username":"sso","role":0}]}}'
 ;;
 */api/admin/user/get?id=4)
  printf '%s\n' '{"code":200,"data":{"id":4,"username":"normal","role":0,"disabled":false,"base_path":"/custom","permission":256,"sso_id":"","password":"dummy-hash"}}'
 ;;
 */api/admin/user/get?id=1)
  printf '%s\n' '{"code":200,"data":{"id":1,"username":"admin","role":2,"base_path":"/","permission":0}}'
 ;;
 */api/admin/user/create|*/api/admin/user/update)
  cat >"$TEST_WORK/posted"
  printf '%s\n' '{"code":200}'
 ;;
 *) exit 1;;
esac
MOCK
chmod 700 "$work/curl"
export PATH="$work:$PATH"
call() { printf '%s' "$2" | "$work/helper" "$1"; }
expect() { printf '%s' "$1" | jq -e "$2" >/dev/null; }
out=$(call list '{}')
expect "$out" '.ok and (.users|length)==7 and ([.users[]|select(.protected)|.id]==[1,2,3,5,6,7]) and all(.users[]; has("password")|not)'
expect "$(call set_disabled '{"id":1,"disabled":true}')" '.error=="protected_or_incompatible_user"'
for id in 5 6 7; do
 expect "$(call set_disabled "{\"id\":$id,\"disabled\":true}")" '.error=="protected_or_incompatible_user"'
 expect "$(call reset_password "{\"id\":$id,\"password\":\"SyntheticTest!123\"}")" '.error=="protected_or_incompatible_user"'
done
[ ! -e "$work/posted" ]
expect "$(call create '{"username":"admin","password":"SyntheticTest!123"}')" '.error=="invalid_username_or_password"'
expect "$(call create '{"username":"user","password":"short"}')" '.error=="invalid_username_or_password"'
expect "$(call set_disabled '{"id":"4;bad","disabled":true}')" '.error=="invalid_id"'
expect "$(call create '{"username":"new_user","password":"SyntheticTest!123","role":2,"permission":65535}')" '.ok'
jq -e '.username=="new_user" and .role==0 and .permission==256 and .base_path=="/" and .disabled==false' "$work/posted" >/dev/null
expect "$(call set_disabled '{"id":4,"disabled":true}')" '.ok'
jq -e '.id==4 and .disabled==true and .password=="" and .base_path=="/custom" and .permission==256' "$work/posted" >/dev/null
expect "$(call reset_password '{"id":4,"password":"SyntheticTest!123"}')" '.ok'
jq -e '.id==4 and .password=="SyntheticTest!123" and .base_path=="/custom" and .permission==256 and .disabled==false' "$work/posted" >/dev/null
sqlite3 "$work/test.db" 'WITH RECURSIVE n(i) AS (SELECT 8 UNION ALL SELECT i+1 FROM n WHERE i<100) INSERT INTO x_users SELECT i,"",0,"" FROM n;'
expect "$(call create '{"username":"new_user","password":"SyntheticTest!123"}')" '.error=="too_many_users"'
echo 'Backend regression tests passed.'
