#!/usr/bin/env python3
"""Checks every addon, then packs them into dist/.

Stockost comes out twice from the same code: the plain one, and MultiAccount
with Jouer.bat, which gathers the characters of several accounts.
"""
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
VARIANTS = {"Stockost": {"": {"Jouer.bat"}, "-MultiAccount": set()}}  # suffix -> files left out

try:
    from lupa.lua51 import LuaRuntime
    compile_lua = LuaRuntime().eval("function(s, n) local f, e = loadstring(s, n) return e end")
except ImportError:
    compile_lua = None


def check(folder):
    """Returns the version. Stops on a missing file or a Lua syntax error."""
    toc = (folder / f"{folder.name}.toc").read_text(encoding="utf-8-sig")
    for line in toc.splitlines():
        line = line.strip()
        if line and not line.startswith("#") and not (folder / line.replace("\\", "/")).is_file():
            sys.exit(f"{folder.name}: {line} is in the .toc but not in the folder")
    if not (folder / "LICENSE").is_file():
        sys.exit(f"{folder.name}: no LICENSE")
    if compile_lua:
        for lua in folder.rglob("*.lua"):
            error = compile_lua(lua.read_text(encoding="utf-8-sig"), "@" + lua.name)
            if error:
                sys.exit(f"{folder.name}: {error}")
    return re.search(r"^## Version:\s*(\S+)", toc, re.M)[1]


def pack(zip_path, folders):
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder, skip in folders:
            for f in sorted(folder.rglob("*")):
                if f.is_file() and f.name not in skip:
                    data = f.read_bytes()
                    if f.suffix == ".bat":  # Windows needs CRLF, whatever git did
                        data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
                    z.writestr(f"{folder.name}/{f.relative_to(folder).as_posix()}", data)
    print(f"  {zip_path.name}  {zip_path.stat().st_size // 1024} KB")


DIST.mkdir(exist_ok=True)
for old in DIST.glob("*.zip"):
    old.unlink()
addons = sorted(p for p in (ROOT / "addons").iterdir() if p.is_dir())
print("Lua syntax:", "checked" if compile_lua else "NOT checked (pip install lupa)")
for folder in addons:
    version = check(folder)
    for suffix, skip in VARIANTS.get(folder.name, {"": set()}).items():
        pack(DIST / f"{folder.name}{suffix}-{version}.zip", [(folder, skip)])
pack(DIST / "Octo-Addons-ALL.zip", [(f, VARIANTS.get(f.name, {}).get("", set())) for f in addons])
