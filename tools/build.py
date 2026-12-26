#!/usr/bin/env python3
"""Checks every addon, then packs them into dist/.

Stockost comes out twice from the same code: the plain one, and MultiAccount
with Jouer.bat, which gathers the characters of several accounts.

File names carry no version, so that links to the latest release never change.
dist/NOTES.md is the text of the release: a page, a version and a download
link for each addon.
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
versions = {}
print("Lua syntax:", "checked" if compile_lua else "NOT checked (pip install lupa)")
for folder in addons:
    version = check(folder)
    for suffix, skip in VARIANTS.get(folder.name, {"": set()}).items():
        pack(DIST / f"{folder.name}{suffix}.zip", [(folder, skip)])
    versions[folder.name] = version
pack(DIST / "Octo-Addons-ALL.zip", [(f, VARIANTS.get(f.name, {}).get("", set())) for f in addons])

URL = "https://github.com/Tahkos-sudo/octo-addons"
GET = URL + "/releases/latest/download/"
notes = [
    "**Click a name to read what the addon does** and how to use it. "
    "*Clique sur un nom pour voir la fiche de l'addon, avec un r\u00e9sum\u00e9 en fran\u00e7ais.*",
    "",
    "| Addon | What it does | Version | Download |",
    "|---|---|---|---|",
]
for name, folder, text in re.findall(r"^\| \[([^\]]+)\]\(addons/(\w+)\) \| ([^|]+) \|", (ROOT / "README.md").read_text(encoding="utf-8"), re.M):
    links = [f"[{folder}{x}.zip]({GET}{folder}{x}.zip)" for x in VARIANTS.get(folder, {"": 0})]
    notes.append(f"| [{name}]({URL}/tree/main/addons/{folder}#readme) | {text.strip()} | {versions.pop(folder)} | {'<br>'.join(links)} |")
if versions:
    sys.exit(f"not in the README table: {', '.join(versions)}")
notes += [
    "",
    f"**Everything at once**: [Octo-Addons-ALL.zip]({GET}Octo-Addons-ALL.zip)",
    "",
    "**Install**: unzip into `Interface\\AddOns`, then restart the game. OctoQuests also needs Questie. "
    "Of the two Stockost, take only one: MultiAccount is for people with several accounts.",
    "",
    "**Installation** : d\u00e9compresse dans `Interface\\AddOns`, puis relance le jeu. OctoQuests a aussi besoin de Questie. "
    "Prends un seul des deux Stockost : MultiAccount est fait pour ceux qui ont plusieurs comptes.",
]
(DIST / "NOTES.md").write_text("\n".join(notes) + "\n", encoding="utf-8")
