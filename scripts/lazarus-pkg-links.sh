#!/usr/bin/env bash
# Upsert Luni package paths in ~/.lazarus/packagefiles.xml (UserPkgLinks).
# lazbuild --add-package-link often only persists Lunilib; the IDE then shows
# "package installed but no valid .lpk" for LuniDesign.

luni_upsert_user_pkg_links() {
  local pcp="${1:-${LAZARUS_PRIMARY_CONFIG_PATH:-${LAZARUS_PCP:-$HOME/.lazarus}}}"
  local repo="${2:?repo root}"
  local pkgxml="$pcp/packagefiles.xml"
  [[ -f "$pkgxml" ]] || {
    echo "luni_upsert_user_pkg_links: missing $pkgxml" >&2
    return 1
  }
  python3 - "$pkgxml" "$repo" <<'PY'
import sys
from datetime import datetime
from pathlib import Path
from xml.etree import ElementTree as ET

pkgxml, repo = Path(sys.argv[1]), Path(sys.argv[2]).resolve()
# Name must match .lpk basename (case-insensitive) or Lazarus drops the UserPkgLink.
links = [
    ("Lunilib", repo / "lunilib.lpk"),
    ("LuniComponents", repo / "packages/luni_components/LuniComponents.lpk"),
    ("LuniDesign", repo / "packages/luni_design/LuniDesign.lpk"),
]
for _name, path in links:
    if not path.is_file():
        print(f"[pkg-links] missing .lpk: {path}", file=sys.stderr)
        sys.exit(1)

tree = ET.parse(pkgxml)
root = tree.getroot()
user = root.find("UserPkgLinks")
if user is None:
    user = ET.SubElement(root, "UserPkgLinks", Version="3", Count="0")

by_name = {}
items = [el for el in list(user) if el.tag.startswith("Item")]
for el in items:
    name_el = el.find("Name")
    if name_el is None:
        continue
    by_name[name_el.get("Value", "")] = el

now = datetime.now().strftime("%Y/%m/%d %H:%M:%S")
for name, path in links:
    abs_path = str(path)
    el = by_name.get(name)
    if el is None:
        idx = len(items) + 1
        el = ET.SubElement(user, f"Item{idx}")
        items.append(el)
        by_name[name] = el
    name_el = el.find("Name")
    if name_el is None:
        name_el = ET.SubElement(el, "Name")
    name_el.set("Value", name)
    fn_el = el.find("Filename")
    if fn_el is None:
        fn_el = ET.SubElement(el, "Filename")
    fn_el.set("Value", abs_path)
    used_el = el.find("LastUsed")
    if used_el is None:
        used_el = ET.SubElement(el, "LastUsed")
    used_el.set("Value", now)

user.set("Count", str(len(items)))
user.set("Version", user.get("Version", "3"))
tree.write(pkgxml, encoding="UTF-8", xml_declaration=True)
print(f"[pkg-links] UserPkgLinks updated ({len(items)} packages) in {pkgxml}")
PY
}