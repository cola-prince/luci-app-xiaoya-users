# luci-app-xiaoya-users

小雅原生多账号管理的独立 OpenWrt LuCI 插件。无需替换小雅镜像、修改小雅前端或新增公网端口。

## 功能

- 在 LuCI → 服务 → 小雅账号管理中查看现有账号。
- 创建独立用户名、密码的普通用户，共享资源库，并拥有只读 WebDAV 权限。
- 启用、禁用账号和重置密码，实时生效，无需重启小雅。
- 保护内置 admin、guest、dav 账号，以及已绑定外部身份或启用双重验证的账号。
- 修改前后自动生成仅 root 可读的普通账号 SQL 快照。

## 兼容性与安装

已在 KWrt 25.12.7 x86/64、容器 `xiaoyaliu/alist:latest`（小雅魔改版，2026-11-26 构建）中验证。其他版本、其他部署布局或更名的容器尚未验证。依赖：

- OpenWrt/KWrt 的 LuCI、rpcd、Docker CLI、flock、jsonfilter；
- 正在运行的 Docker 容器 `xiaoya`，容器内具备 jq、sqlite3、curl；
- 容器内 SQLite 数据库 `/opt/alist/data/data.db`，以及绑定到容器环回地址的原生管理 API `127.0.0.1:5244`。

### IPK 安装（推荐，适用于 opkg 系统）

从 [GitHub Releases](https://github.com/cola-prince/luci-app-xiaoya-users/releases/latest) 下载 `luci-app-xiaoya-users_0.1.1-r1_all.ipk`。可在 LuCI「系统 → 软件包」上传安装，也可将文件复制到路由器：

```sh
opkg install /tmp/luci-app-xiaoya-users_0.1.1-r1_all.ipk
```

升级时安装更新版本的 IPK 即可，卸载使用 `opkg remove luci-app-xiaoya-users`。已有源码安装可直接迁移到 IPK（前提是这些插件文件未被其他软件包占用）。不会删除现有账号或备份，不需要重启小雅。架构标记为 all，不含本地二进制；实际在 KWrt 25.12.7 x86/64 从源码安装迁移到 IPK 成功，原生账号表指纹一致且小雅未重启。目前仅测试了该 opkg 环境，使用 apk 的发行版不能直接安装 IPK。

### 源码安装（备选）

下载 [v0.1.1 源码包](https://github.com/cola-prince/luci-app-xiaoya-users/archive/refs/tags/v0.1.1.tar.gz)，解压到路由器临时目录，**先检查脚本**，以 root 在 OpenWrt 上运行：

```sh
tar -xzf luci-app-xiaoya-users-0.1.1.tar.gz
cd luci-app-xiaoya-users-0.1.1
sh install.sh
```

重新打开 LuCI → 服务 → 小雅账号管理。使用可信局域网/HTTPS 管理密码。已存在相同名称插件时，源码安装会更新插件文件，不会修改账号数据库。IPK 由标准 opkg 归档格式打包，不需要交叉编译。可在仓库根目录运行 `python tools/build_ipk.py` 复现安装包；Makefile 另可作为 LuCI feed 中 applications/luci-app-xiaoya-users 的构建入口。尚未验证 SDK 构建及 APK。

卸载源码安装：

```sh
sh uninstall.sh
```

卸载不会删除账号或已有备份；不会重启小雅。若通过 opkg 安装，源码脚本会拒绝覆盖/卸载已被 opkg 管理的插件，请通过对应包管理器操作。

## 账号数据与备份

账号最终写入小雅原生 SQLite 数据库的 `x_users` 表，而不是另建认证系统。实际数据库通常位于 Docker 数据卷，容器重建前请确认该卷是否保留。

- 插件自动备份路径：OpenWrt 主机 `/root/xiaoya-user-manager/backups/`。
- 每次写操作前生成快照；备份失败则中止修改。成功后再生成一份快照。
- SQL 包含普通用户的用户名、密码哈希、权限、账号状态等认证数据，不包含内置 admin/guest/dav 行。
- 插件通过 sysupgrade keep 清单保留文件及备份；仍应将备份加密保存到其他设备，不能只依赖路由器。
- 当前不自动恢复，也不自动删除历史备份。若镜像重建数据库，需要检查表结构、用户名与 ID 冲突，再选择性恢复普通账号。切勿盲目执行快照覆盖内置用户。
- 备份可能含密码哈希等敏感信息，**不要提交到 GitHub、公开分享或直接执行不可信 SQL**。

## 安全边界

LuCI ACL 区分读取和写入权限；后端只向本地容器的固定管理 API 发出请求，管理令牌不返回浏览器。不会开放小雅原有禁止访问的管理路由。普通用户的新增权限固定为只读 WebDAV；不支持删除用户、资源隔离配置、管理员编辑；目前最多支持 100 个账号（含内置账号）。

禁用账号后，该账号不能继续通过原生 API 浏览或获取新链接，也不能 WebDAV 访问；已签发的播放/下载直链不会立即撤销。重新启用时，旧会话可能再次有效。原生 API 甚至可能向禁用用户返回 token，但后续资源访问会被拒绝。请勿把启停当作所有旧链接的即时撤销功能。

## 验证

已使用同一镜像、无生产挂载及外部网络的隔离容器验证新增、登录、只读 WebDAV、禁用、启用、重置密码、后台进程重启后的持久性以及内置账号保护。实际 OpenWrt LuCI 页面验证菜单、列表和未登录 RPC 拒绝。发布版额外检查 OTP/GitHub/SSO 关联，避免更新账号时丢失原生 API 不返回的认证字段；并明确禁止 curl 读取用户配置或使用代理。`tests/backend.sh` 和 `tests/wrapper.sh` 使用合成数据和模拟 HTTP/Docker 测试边界，无需连接实际小雅。在同一镜像的隔离容器中，两组回归测试均通过；模拟 OpenWrt 主机安装、重复更新、卸载测试通过，备份文件保留。完整容器重建、后续镜像升级及其他 OpenWrt 版本尚未验证；更新前建议备份并在升级后检查用户列表。

## 许可

MIT。本项目为独立社区插件，与小雅、AList、OpenWrt 官方无隶属关系。
