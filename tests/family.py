"""The family check: every EverlookDB addon's page in /edb, every tab, row, link and the gold button clicked.

Each addon found on disk is loaded with EverlookDB into a fresh game (EverlookUI's WoW mock and layout, missing game
APIs stubbed as no-ops), its page is opened in /edb and tests/family.lua clicks everything on it: each click must draw
something inside /edb's pane or put a window of ours in front (with a title bar), without errors. An addon that isn't
on this computer is skipped.

Usage: python -P tests/family.py [folder ...]
"""
import os
import re
import sys
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parent.parent
LIB = Path("D:/Dev/EverlookUI")
FAMILY = {
    "EverlookDBAuctions": "D:/Dev/EverlookDBAuctions",
    "EverlookDBCrafting": "D:/Dev/EverlookDBCrafting",
    "EverlookDBQuests": "D:/Development_Projects/wowaddons/EverlookDBQuests",
    "EverlookDBCamping": "D:/Dev/EverlookDBCamping",
    "EverlookPets": "D:/Dev/EverlookPets",
    "MouseoverMacros": "D:/Dev/MouseoverMacros",
    "EverlookBar": "D:/Dev/EverlookBar",
    "Whack": "D:/Dev/Whack",
    "EverlookDBMail": "D:/Dev/EverlookDBMail",
    "EverlookDBChat": "D:/Dev/EverlookDBChat",
    "PlayerNotes": "D:/Dev/PlayerNotes",
    "LatticePartyRaidFrames": "D:/Dev/Lattice",
    "AuraCode": "D:/Dev/AuraCode",
}

# Can't be loaded in the mock: checked in game instead.
OFFLINE_SKIP = {
    "EverlookDBChat": "built on Ace libraries and Blizzard's chat frames, which the mock doesn't have",
}

STUBS = r'''
local function stubTable() return setmetatable({}, { __index = function(t, k) local f = function() end; rawset(t, k, f); return f end }) end
GetNumMacros = GetNumMacros or function() return 0, 0 end
GetMacroInfo = GetMacroInfo or function() return nil end
GetMacroIndexByName = GetMacroIndexByName or function() return 0 end
UnitFactionGroup = UnitFactionGroup or function() return "Alliance", "Alliance" end
UnitLevel = UnitLevel or function() return 20 end
UnitClass = UnitClass or function() return "Hunter", "HUNTER", 3 end
UnitRace = UnitRace or function() return "Dwarf", "Dwarf", 3 end
GetRealmName = GetRealmName or function() return "Realm" end
time = time or os.time
date = date or os.date
GetInstanceInfo = GetInstanceInfo or function() return "Elwynn Forest", "none", 0, "", 5, 0, false, 0 end
CreateFont = CreateFont or function(name) local fs = UIParent:CreateFontString(name); if name then _G[name] = fs end; fs.CopyFontObject = function() end; return fs end
Minimap = Minimap or CreateFrame("Frame", "Minimap", UIParent)
setmetatable(_G, { __index = function(_, k)
	if type(k) == "string" and (k:match("^C_") or k:match("^Enum")) then local t = stubTable(); rawset(_G, k, t); return t end
	if type(k) == "string" and k:match("^[A-Z][%w_]*$") then return nil end
end })
'''


def toc_files(addon: Path):
    tocs = sorted(addon.glob("*.toc"))
    toc = next((t for t in tocs if not re.search(r"[-_](Classic|Vanilla|TBC|Wrath|Cata|Mainline|BCC)$", t.stem, re.I)), tocs[0])
    files = []
    for line in toc.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        p = addon / line.replace("\\", "/")
        if p.suffix.lower() == ".lua":
            files.append(p)
        elif p.suffix.lower() == ".xml" and p.exists():
            for m in re.finditer(r'<(?:Script|Include) file="([^"]+)"', p.read_text(encoding="utf-8", errors="replace")):
                q = p.parent / m.group(1).replace("\\", "/")
                if q.suffix.lower() == ".lua":
                    files.append(q)
    return toc.stem, files


def check(folder: str, path: Path):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((LIB / "tests" / "wowmock.lua").read_text(encoding="utf-8"))
    lua.execute((LIB / "tests" / "layout.lua").read_text(encoding="utf-8"))
    lua.execute(STUBS)
    load = lua.eval("function(src, chunk, ...) local f, err = loadstring(src, chunk); if not f then return false, (tostring(err):gsub('[\\128-\\255]', '?')) end "
                    "local ok, e = pcall(f, ...); if ok then return true end return false, (tostring(e):gsub('[\\128-\\255]', '?')) end")
    skipped = []
    namespaces = {}
    for addon in (ROOT, path):
        name, files = toc_files(addon)
        ns = lua.table()
        namespaces[name] = ns
        for f in files:
            if not f.exists():
                continue
            argname = name
            res = load(f.read_bytes().decode("utf-8-sig", errors="replace"), "@" + f.name, argname, ns)
            ok = res[0] if isinstance(res, tuple) else res
            if not ok:
                skipped.append(f"{name}/{f.name}: {res[1] if isinstance(res, tuple) else ''}")
    names = list(namespaces)
    lua.execute('''C_AddOns = C_AddOns or {}
local loaded = { %s }
C_AddOns.IsAddOnLoaded = function(n) return loaded[n] or false end
C_AddOns.DoesAddOnExist = function(n) return loaded[n] or false end''' % ", ".join(f'["{n}"] = true' for n in names))
    lua.eval('''function(names)
		for i = 1, #names do pcall(MOCK.Fire, "ADDON_LOADED", names[i]) end
		for _, ev in ipairs({ { "PLAYER_LOGIN" }, { "PLAYER_ENTERING_WORLD", true, false }, { "SPELLS_CHANGED" } }) do pcall(MOCK.Fire, unpack(ev)) end
		pcall(MOCK.RunTimers)
	end''')(lua.table_from(names))
    runner = lua.eval("function(src, ...) local f = assert(loadstring(src, '@family.lua')); return f(...) end")
    problems, seen = runner((ROOT / "tests" / "family.lua").read_text(encoding="utf-8"), folder, namespaces["EverlookDB"])
    problems = [problems[i] for i in range(1, len(problems) + 1)]
    seen = [seen[i] for i in range(1, len(seen) + 1)]
    return problems, seen, skipped


# Moving is the family's own (EverlookUI 30: UI.Movable / UI.Sizable): no window of ours uses the game's mover, sizer
# or clamping, which made windows jump. The files below hold on-screen pieces placed in an unlock mode (text areas,
# bars, unit frame boxes, aura displays, the minimap), not windows: each puts itself back by its own layout after a
# drag. Menus and tooltip-like hints that can't be dragged may stay clamped.
GAME_MOVER_OK = {
    "Whack": {"Display.lua", "Procs.lua"},
    "LatticePartyRaidFrames": {"Mover.lua"},
    "AuraCode": {"Engine.lua"},
    "EverlookBar": {"Bars.lua", "Minimap.lua", "Unlock.lua", "PluginDrag.lua"},
    "EverlookDBChat": {"ChatFrames.lua", "Placement.lua", "Memory.lua", "ChatTabs.lua"},
    "EverlookDBQuests": {"Tracker.lua"},  # the quest tracker: put back by its top right corner after each drag
}
GAME_MOVER = re.compile(r"[:.]StartMoving\b|[:.]StartSizing\b")


def mover_problems(folder: str, path: Path):
    """Lines in an addon's own files (not its Libs) that start the game's mover or sizer."""
    out = []
    allowed = GAME_MOVER_OK.get(folder, set())
    for f in sorted(path.rglob("*.lua")):
        rel = f.relative_to(path).as_posix()
        if rel.startswith(("Libs/", "tests/", "tools/", ".")) or f.name in allowed:
            continue
        for n, line in enumerate(f.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = line.split("--", 1)[0]
            if GAME_MOVER.search(code):
                out.append(f"{rel}:{n}: the game's mover or sizer (use UI.Movable / UI.Sizable): {line.strip()[:90]}")
    return out


def main() -> int:
    wanted = sys.argv[1:] or list(FAMILY)
    failures = 0
    # EverlookDB itself and the shared library first
    own = mover_problems("EverlookDB", ROOT) + mover_problems("EverlookUI", LIB)
    if own:
        failures += 1
        print("  FAIL EverlookDB / EverlookUI")
        for p in own:
            print(f"         {p}")
    for folder in wanted:
        path = Path(FAMILY.get(folder, folder))
        if not path.exists():
            print(f"  skip {folder}: not on this computer")
            continue
        if folder in OFFLINE_SKIP:
            movers = mover_problems(folder, path)
            if movers:
                failures += 1
                print(f"  FAIL {folder}")
                for p in movers:
                    print(f"         {p}")
            print(f"  skip {folder}: {OFFLINE_SKIP[folder]}")
            continue
        try:
            problems, seen, skipped = check(folder, path)
        except Exception as e:  # a crash in one addon's game doesn't stop the others
            problems, seen, skipped = [f"crashed: {e}"], [], []
        problems = list(problems) + mover_problems(folder, path)
        for s in skipped:
            print(f"       (didn't load in the mock: {s})")
        if problems:
            failures += 1
            print(f"  FAIL {folder}")
            for p in problems:
                print(f"         {p}")
        else:
            print(f"  ok   {folder}: {len(seen)} clicks")
        for s in seen:
            print(f"         {s}")
    print(f"\nfamily: {failures} of {len(wanted)} addons with problems")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
