"""Build the small Lua LuCI package without an OpenWrt cross compiler."""
from pathlib import Path
import gzip
import hashlib
import io
import tarfile
import zipfile
import time

BUILD_TIME = int(time.time())

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src"
VERSION = "0.1.0-3"

def archive(entries):
    out = io.BytesIO()
    with gzip.GzipFile(fileobj=out, mode="wb", mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w") as tar:
            directories = set()
            for name, _, _ in entries:
                parent = Path(name).parent
                while str(parent) != ".":
                    directories.add(parent.as_posix())
                    parent = parent.parent
            for name in sorted(directories, key=lambda x: (x.count("/"), x)):
                info = tarfile.TarInfo("./" + name + "/")
                info.type = tarfile.DIRTYPE
                info.mode = 0o755
                info.mtime = BUILD_TIME
                tar.addfile(info)
            for name, data, mode in entries:
                info = tarfile.TarInfo("./" + name)
                info.mode = mode
                info.size = len(data)
                info.mtime = BUILD_TIME
                tar.addfile(info, io.BytesIO(data))
    return out.getvalue()

files = []
for path in sorted(SRC.rglob("*")):
    if path.is_file():
        name = path.relative_to(SRC).as_posix()
        mode = 0o755 if name.startswith(("usr/libexec/", "etc/init.d/")) else 0o600 if name.startswith("etc/config/") else 0o644
        files.append((name, path.read_bytes(), mode))

control = f"""Package: luci-app-luckybackup
Version: {VERSION}
Architecture: all
Maintainer: Local Lucky Backup Assistant
Section: luci
Priority: optional
Depends: luci-base, lua, luci-lib-nixio, luci-lib-jsonc, libuci-lua, curl, openssl-util, unzip
Installed-Size: {sum(len(data) for _, data, _ in files)}
License: GPL-3.0-only
Description: Lightweight Lucky backup assistant with Lua LuCI UI and verified WebDAV upload
""".encode()
postinst = b'''#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
chmod 600 /etc/config/luckybackup
/etc/init.d/luckybackup enable
/usr/bin/lua -e 'local f=require("nixio.fs"); f.unlink("/tmp/luci-indexcache")'
exit 0
'''
prerm = b'''#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
uci -q set luckybackup.main.enabled=0
uci -q commit luckybackup
/usr/libexec/luckybackup cron
/etc/init.d/luckybackup disable
exit 0
'''
postrm = b'''#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
/usr/bin/lua -e 'local f=require("nixio.fs"); f.unlink("/tmp/luci-indexcache"); f.unlink("/tmp/luci-modulecache/6C7563692E636F6E74726F6C6C65722E6C75636B796261636B7570")'
exit 0
'''
ctrl = archive([
    ("control", control, 0o644),
    ("conffiles", b"/etc/config/luckybackup\n", 0o644),
    ("postinst", postinst, 0o755),
    ("prerm", prerm, 0o755),
    ("postrm", postrm, 0o755),
])
package = archive([("debian-binary", b"2.0\n", 0o644), ("control.tar.gz", ctrl, 0o644), ("data.tar.gz", archive(files), 0o644)])
target = ROOT / f"luci-app-luckybackup_{VERSION}_all.ipk"
target.write_bytes(package)
source = ROOT / f"luci-app-luckybackup_{VERSION}_source.zip"
with zipfile.ZipFile(source, "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(SRC.rglob("*")):
        if p.is_file():
            z.write(p, "luci-app-luckybackup/" + p.relative_to(ROOT).as_posix())
    z.write(__file__, "luci-app-luckybackup/build.py")
print("IPK", target, "bytes", len(package), "sha256", hashlib.sha256(package).hexdigest())
print("Installed file bytes", sum(len(data) for _, data, _ in files))
print("Source", source)
