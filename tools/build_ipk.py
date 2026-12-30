#!/usr/bin/env python3
"""Build the architecture-independent files into an OpenWrt opkg IPK."""
from __future__ import annotations

import gzip
import io
import os
import re
import tarfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
NAME = "luci-app-xiaoya-users"
VERSION = re.search(r"^PKG_VERSION:=(\S+)$", (ROOT / "Makefile").read_text(), re.M)[1]
RELEASE = re.search(r"^PKG_RELEASE:=(\S+)$", (ROOT / "Makefile").read_text(), re.M)[1]
EPOCH = int(os.environ.get("SOURCE_DATE_EPOCH", "0"))

# Explicit allowlist. Never package runtime databases, backups, credentials,
# git metadata, test fixtures, or any other files in the checkout.
FILES = {
    "usr/libexec/xiaoya-users-backend": ("root/usr/libexec/xiaoya-users-backend", 0o700),
    "usr/libexec/rpcd/luci.xiaoya.users": ("root/usr/libexec/rpcd/luci.xiaoya.users", 0o755),
    "www/luci-static/resources/view/xiaoya/users.js": ("htdocs/luci-static/resources/view/xiaoya/users.js", 0o644),
    "usr/share/luci/menu.d/luci-app-xiaoya-users.json": ("root/usr/share/luci/menu.d/luci-app-xiaoya-users.json", 0o644),
    "usr/share/rpcd/acl.d/luci-app-xiaoya-users.json": ("root/usr/share/rpcd/acl.d/luci-app-xiaoya-users.json", 0o644),
    "lib/upgrade/keep.d/luci-app-xiaoya-users": ("root/lib/upgrade/keep.d/luci-app-xiaoya-users", 0o644),
}

POSTINST = b"""#!/bin/sh
[ -n "${IPKG_INSTROOT:-}" ] && exit 0
rm -f /tmp/luci-indexcache.*.json
/etc/init.d/rpcd reload || exit 1
exit 0
"""
POSTRM = b"""#!/bin/sh
[ -n "${IPKG_INSTROOT:-}" ] && exit 0
# Keep user snapshots through future firmware upgrades, even after removal.
if [ -d /root/xiaoya-user-manager/backups ]; then
    mkdir -p /lib/upgrade/keep.d || exit 1
    printf '/root/xiaoya-user-manager/\\n' > /lib/upgrade/keep.d/xiaoya-user-backups || exit 1
fi
rm -f /tmp/luci-indexcache.*.json
/etc/init.d/rpcd reload || exit 1
exit 0
"""


def archive(entries: dict[str, tuple[bytes | None, int]], *, sort: bool = True) -> bytes:
    result = io.BytesIO()
    with tarfile.open(fileobj=result, mode="w", format=tarfile.GNU_FORMAT) as tar:
        for name, (data, mode) in (sorted(entries.items()) if sort else entries.items()):
            info = tarfile.TarInfo(name="./" + name)
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            info.mode = mode
            info.mtime = EPOCH
            if data is None:
                info.type = tarfile.DIRTYPE
                tar.addfile(info)
            else:
                info.size = len(data)
                tar.addfile(info, io.BytesIO(data))
    return result.getvalue()


def main() -> None:
    entries: dict[str, tuple[bytes | None, int]] = {}
    for dest, (src, mode) in FILES.items():
        for parent in PurePosixPath(dest).parents:
            if str(parent) != ".":
                entries.setdefault(str(parent), (None, 0o755))
        path = ROOT / src
        if not path.is_file() or path.is_symlink():
            raise RuntimeError(f"Missing or unexpected source: {src}")
        entries[dest] = (path.read_bytes(), mode)

    data = archive(entries)
    version = f"{VERSION}-r{RELEASE}"
    control = (
        f"Package: {NAME}\nVersion: {version}\nArchitecture: all\n"
        "Depends: luci-base, docker, flock, jsonfilter\n"
        "Section: luci\nPriority: optional\nMaintainer: cola-prince\n"
        f"Installed-Size: {len(data)}\nLicense: MIT\n"
        "Description: Native Xiaoya multi-account management for OpenWrt LuCI.\n"
    ).encode("utf-8")
    control_archive = archive({
        "control": (control, 0o644),
        "postinst": (POSTINST, 0o755),
        "postrm": (POSTRM, 0o755),
    })
    # OpenWrt's ipkg-build format: gzip-compressed tar containing these files.
    ipk = gzip.compress(archive({
        "debian-binary": (b"2.0\n", 0o644),
        "data.tar.gz": (gzip.compress(data, mtime=EPOCH), 0o644),
        "control.tar.gz": (gzip.compress(control_archive, mtime=EPOCH), 0o644),
    }, sort=False), mtime=EPOCH)
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    output = dist / f"{NAME}_{version}_all.ipk"
    output.write_bytes(ipk)
    print(output)


if __name__ == "__main__":
    main()
