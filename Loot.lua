-- EverlookDB Collector: the dungeon loot browser (/edb loot). Pick a dungeon or raid, then a boss (or its trash), and
-- see what drops with how often; search all loot; filter by your class, armor type and slot. Data: LootData.lua,
-- written by Quarry's tools/loot_addon_data.py. Reads your bags only to tick what you already have; saves nothing
-- but the window's place and filters (EverlookDBSettings.loot).
local ADDON, ns = ...
local UI = LibStub("EverlookUI-1")
local U = UI.Util
local app = ns.app
local D = ns.LootData
if not app or not D then return end

local Loot = {}
ns.Loot = Loot

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------
local itemCache = {}

-- { id, name, q, ilvl, inv, cls, sub, req, classes } of an item in the data, or nil.
function Loot.Item(id)
  local it = itemCache[id]
  if it ~= nil then return it or nil end
  local s = D.items[id]
  if not s then itemCache[id] = false return nil end
  local name, q, ilvl, inv, cls, sub, req, classes, st = s:match("^(.-)|(%-?%d+)|(%-?%d+)|(%-?%d+)|(%-?%d+)|(%-?%d+)|(%-?%d+)|(%-?%d+)|?(.*)$")
  if not name then itemCache[id] = false return nil end
  it = { id = id, name = name, q = tonumber(q), ilvl = tonumber(ilvl), inv = tonumber(inv), cls = tonumber(cls),
    sub = tonumber(sub), req = tonumber(req), classes = tonumber(classes), stats = {} }
  -- its stats ("agi:12,sta:5"), for the search
  for k, v in (st or ""):gmatch("([%a_]+):([%d%.]+)") do it.stats[k] = tonumber(v) end
  itemCache[id] = it
  return it
end

-- A loot string as rows: { id, chance (0..1 or nil), src, drops, n, npc }.
function Loot.Parse(s, trash)
  local rows = {}
  for entry in (s or ""):gmatch("%S+") do
    local f = {}
    for part in entry:gmatch("[^:]+") do f[#f + 1] = part end
    local id, ch, src = tonumber(f[1]), tonumber(f[2]) or 0, f[3]
    if id and src then
      local r = { id = id, chance = ch > 0 and ch / 10000 or nil, src = src }
      local k = 4
      if src == "p" then r.drops, r.n, k = tonumber(f[4]), tonumber(f[5]), 6 end
      if trash then r.npc = tonumber(f[k]) end
      rows[#rows + 1] = r
    end
  end
  return rows
end

local parsed = setmetatable({}, { __mode = "k" })
-- The rows of a boss ({ name, npc, loot }) or of an instance's trash.
function Loot.BossRows(inst, b)
  local key = b or inst
  if not parsed[key] then
    if b then parsed[key] = Loot.Parse(b[3]) else parsed[key] = Loot.Parse(inst.trash, true) end
  end
  return parsed[key]
end

function Loot.Instances() return D.instances end

-- Every drop of every boss: { row, inst, boss name or nil (trash) }, built on first use.
local everything
function Loot.All()
  if everything then return everything end
  everything = {}
  for _, inst in ipairs(D.instances) do
    for _, b in ipairs(inst.bosses) do
      for _, r in ipairs(Loot.BossRows(inst, b)) do everything[#everything + 1] = { row = r, inst = inst, boss = b[1] } end
    end
    for _, r in ipairs(Loot.BossRows(inst)) do everything[#everything + 1] = { row = r, inst = inst } end
  end
  return everything
end

-- item -> { { row, inst, boss }, ... } (best chance first), for "where does this drop".
local byItem
function Loot.WhereDrops(id)
  if not byItem then
    byItem = {}
    for _, e in ipairs(Loot.All()) do
      local l = byItem[e.row.id]
      if not l then l = {}; byItem[e.row.id] = l end
      l[#l + 1] = e
    end
    for _, l in pairs(byItem) do table.sort(l, function(a, b) return (a.row.chance or 0) > (b.row.chance or 0) end) end
  end
  return byItem[id]
end

------------------------------------------------------------------------
-- Words
------------------------------------------------------------------------
local SLOT_NAMES = {
  [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
  [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Trinket", [13] = "One-Hand", [14] = "Shield", [15] = "Ranged",
  [16] = "Back", [17] = "Two-Hand", [18] = "Bag", [19] = "Tabard", [20] = "Chest", [21] = "Main Hand", [22] = "Off Hand",
  [23] = "Held In Off-hand", [24] = "Ammo", [25] = "Thrown", [26] = "Ranged", [28] = "Relic",
}
local SLOT_GLOBALS = {
  [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [4] = "INVTYPE_BODY", [5] = "INVTYPE_CHEST",
  [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
  [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [13] = "INVTYPE_WEAPON", [14] = "INVTYPE_SHIELD", [15] = "INVTYPE_RANGED",
  [16] = "INVTYPE_CLOAK", [17] = "INVTYPE_2HWEAPON", [18] = "INVTYPE_BAG", [19] = "INVTYPE_TABARD", [20] = "INVTYPE_ROBE",
  [21] = "INVTYPE_WEAPONMAINHAND", [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE", [24] = "INVTYPE_AMMO",
  [25] = "INVTYPE_THROWN", [26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC",
}
local ARMOR = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield", [7] = "Libram", [8] = "Idol", [9] = "Totem" }
local WEAPON = { [0] = "Axe", [1] = "Axe", [2] = "Bow", [3] = "Gun", [4] = "Mace", [5] = "Mace", [6] = "Polearm", [7] = "Sword",
  [8] = "Sword", [10] = "Staff", [13] = "Fist Weapon", [14] = "Miscellaneous", [15] = "Dagger", [16] = "Thrown", [18] = "Crossbow",
  [19] = "Wand", [20] = "Fishing Pole" }

local function slotName(inv)
  local g = SLOT_GLOBALS[inv] and _G[SLOT_GLOBALS[inv]]
  return type(g) == "string" and g or SLOT_NAMES[inv]
end

local function subName(it)
  local get = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
  if get then
    local ok, n = pcall(get, it.cls, it.sub)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  if it.cls == 4 then return ARMOR[it.sub] elseif it.cls == 2 then return WEAPON[it.sub] end
end

-- "Head · Plate · item level 52 · level 47"
function Loot.Describe(it)
  local parts = {}
  local slot = it.inv > 0 and slotName(it.inv)
  if slot then parts[#parts + 1] = slot end
  if it.cls == 4 and it.sub >= 1 and it.sub <= 4 and it.inv ~= 16 then parts[#parts + 1] = subName(it)
  elseif it.cls == 2 then parts[#parts + 1] = subName(it)
  elseif it.cls == 9 then parts[#parts + 1] = "Recipe" end
  -- its stats ("+11 Str +3 Sta") say more than its item level; the item level only when it has none
  local st = {}
  for _, k in ipairs(Loot.STAT_ORDER) do
    local v = it.stats and it.stats[k]
    if v then st[#st + 1] = (k == "crit" or k == "hit") and ("+%s%% %s"):format(v, Loot.STAT_LABEL[k]) or ("+%s %s"):format(v, Loot.STAT_LABEL[k]) end
  end
  if #st > 0 then parts[#parts + 1] = table.concat(st, " ")
  elseif it.ilvl > 0 and it.inv > 0 then parts[#parts + 1] = "item level " .. it.ilvl end
  if it.req > 1 then parts[#parts + 1] = "level " .. it.req end
  return table.concat(parts, "  \194\183  ")
end

local function pct(ch)
  local p = ch * 100
  if p >= 99.5 then return "100%" end
  if p >= 10 then return ("%d%%"):format(math.floor(p + 0.5)) end
  if p >= 1 then return (("%.1f%%"):format(p):gsub("%.0%%", "%%")) end
  return ("%.1f%%"):format(math.max(p, 0.1))
end

-- The chance column: "12%", "~12%" (an estimate), "2 of 9" (a small players' sample) or "?" (drops, how often unknown).
function Loot.ChanceText(r)
  if r.src == "p" then
    if (r.n or 0) < 30 then return ("%d of %d"):format(r.drops or 0, r.n or 0) end
    return pct(r.chance or 0)
  elseif r.src == "e" then return r.chance and ("~" .. pct(r.chance)) or "?"
  elseif r.chance then return pct(r.chance) end
  return "?"
end

-- Where a chance comes from, in words, for the tooltip.
function Loot.ChanceNote(r)
  if r.src == "p" then
    local n = r.n or 0
    local s = ("Players saw it drop %d %s in %d %s."):format(r.drops or 0, r.drops == 1 and "time" or "times", n, n == 1 and "kill" or "kills")
    if n < 30 then s = s .. " Too few kills for a drop chance yet." end
    return s
  elseif r.src == "f" then return "Drop chance as ForeverDB.net's players saw it in WoW Forever."
  elseif r.src == "e" then return r.chance and "An estimate (~): not measured in WoW Forever yet." or "Drops here."
  end
  return "Drops here; how often isn't known yet."
end

------------------------------------------------------------------------
-- Filters
------------------------------------------------------------------------
-- the best armor each class wears, and the weapon types it can learn (Classic rules)
local CLASS_ARMOR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local CLASS_EXTRA = { WARRIOR = { [6] = true }, PALADIN = { [6] = true, [7] = true }, SHAMAN = { [6] = true, [9] = true },
  DRUID = { [8] = true } }
local CLASS_WEAPONS = {
  WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
  PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
  HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
  ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
  PRIEST = { 4, 10, 15, 19 },
  SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
  MAGE = { 7, 10, 15, 19 },
  WARLOCK = { 7, 10, 15, 19 },
  DRUID = { 4, 5, 10, 13, 15 },
}
local weaponSet = {}
for c, l in pairs(CLASS_WEAPONS) do
  weaponSet[c] = {}
  for _, s in ipairs(l) do weaponSet[c][s] = true end
  weaponSet[c][14], weaponSet[c][20] = true, true
end

local function playerClass()
  local _, file, id = UnitClass("player")
  return file, id
end

-- Whether your class can use the item (any item that isn't gear counts as usable).
function Loot.Usable(it, file, id)
  if not file then file, id = playerClass() end
  if it.classes and it.classes > 0 and id and id >= 1 then
    if math.floor(it.classes / 2 ^ (id - 1)) % 2 == 0 then return false end
  end
  if it.cls == 4 and it.inv ~= 16 then
    if it.sub >= 1 and it.sub <= 4 then return it.sub <= (CLASS_ARMOR[file] or 4) end
    if it.sub >= 6 then return CLASS_EXTRA[file] and CLASS_EXTRA[file][it.sub] or false end
  elseif it.cls == 2 then
    return not weaponSet[file] or weaponSet[file][it.sub] or false
  end
  return true
end

Loot.SLOTS = {
  { value = "any", text = "Any slot" },
  { value = "head", text = "Head", inv = { 1 } }, { value = "neck", text = "Neck", inv = { 2 } },
  { value = "shoulder", text = "Shoulder", inv = { 3 } }, { value = "back", text = "Back", inv = { 16 } },
  { value = "chest", text = "Chest", inv = { 5, 20 } }, { value = "wrist", text = "Wrist", inv = { 9 } },
  { value = "hands", text = "Hands", inv = { 10 } }, { value = "waist", text = "Waist", inv = { 6 } },
  { value = "legs", text = "Legs", inv = { 7 } }, { value = "feet", text = "Feet", inv = { 8 } },
  { value = "finger", text = "Finger", inv = { 11 } }, { value = "trinket", text = "Trinket", inv = { 12 } },
  { value = "onehand", text = "One-hand and main hand", inv = { 13, 21 } }, { value = "twohand", text = "Two-hand", inv = { 17 } },
  { value = "offhand", text = "Off hand and shield", inv = { 14, 22, 23 } }, { value = "ranged", text = "Ranged, wand, relic", inv = { 15, 25, 26, 28 } },
  { value = "recipe", text = "Recipes" }, { value = "other", text = "Everything else" },
}
Loot.ARMORS = {
  { value = "any", text = "Any armor" }, { value = 1, text = "Cloth" }, { value = 2, text = "Leather" },
  { value = 3, text = "Mail" }, { value = 4, text = "Plate" },
}
local slotInv = {}
for _, s in ipairs(Loot.SLOTS) do
  if s.inv then slotInv[s.value] = {}; for _, i in ipairs(s.inv) do slotInv[s.value][i] = true end end
end

-- f = { mine, slot, armor }
function Loot.Passes(it, f)
  if f.mine and not Loot.Usable(it) then return false end
  local slot = f.slot or "any"
  if slot == "recipe" then
    if it.cls ~= 9 then return false end
  elseif slot == "other" then
    if it.cls == 9 or (it.inv > 0 and it.inv ~= 18 and it.inv ~= 24 and it.inv ~= 4 and it.inv ~= 19) then return false end
  elseif slot ~= "any" and not (slotInv[slot] and slotInv[slot][it.inv]) then
    return false
  end
  local armor = f.armor or "any"
  if armor ~= "any" and not (it.cls == 4 and it.sub == armor and it.inv ~= 16) then return false end
  return true
end

local function lower(s) return (s or ""):lower() end

-- What the search understands besides names: stats, what kind of item, and dungeon nicknames.
local STAT_WORDS = {
  str = "str", strength = "str", agi = "agi", agility = "agi", sta = "sta", stam = "sta", stamina = "sta",
  int = "int", intellect = "int", spi = "spi", spirit = "spi", ap = "attack_power", sp = "spell_power",
  spellpower = "spell_power", heal = "healing", healing = "healing", crit = "crit", hit = "hit", mp5 = "mp5",
  def = "defense", defense = "defense", defence = "defense",
}
local STAT_PAIRS = { ["attack power"] = "attack_power", ["spell power"] = "spell_power", ["spell damage"] = "spell_power" }
Loot.STAT_ORDER = { "str", "agi", "sta", "int", "spi", "attack_power", "spell_power", "healing", "crit", "hit", "mp5", "defense" }
Loot.STAT_LABEL = { str = "Str", agi = "Agi", sta = "Sta", int = "Int", spi = "Spi", attack_power = "AP",
  spell_power = "Spell power", healing = "Healing", crit = "Crit", hit = "Hit", mp5 = "Mp5", defense = "Def" }
-- item class 2 (weapons) subclasses, class 4 (armor) subclasses, and slots (inventory types)
local KIND_WORDS = {
  axe = { w = { 0, 1 } }, axes = { w = { 0, 1 } }, mace = { w = { 4, 5 } }, maces = { w = { 4, 5 } },
  sword = { w = { 7, 8 } }, swords = { w = { 7, 8 } }, staff = { w = { 10 } }, staves = { w = { 10 } },
  polearm = { w = { 6 } }, polearms = { w = { 6 } }, dagger = { w = { 15 } }, daggers = { w = { 15 } },
  fist = { w = { 13 } }, bow = { w = { 2 } }, bows = { w = { 2 } }, gun = { w = { 3 } }, guns = { w = { 3 } },
  crossbow = { w = { 18 } }, wand = { w = { 19 } }, wands = { w = { 19 } }, thrown = { w = { 16 } },
  cloth = { a = 1 }, leather = { a = 2 }, mail = { a = 3 }, plate = { a = 4 }, shield = { inv = { 14 } },
  ["2h"] = { inv = { 17 } }, twohand = { inv = { 17 } }, ["two-hand"] = { inv = { 17 } },
  ["1h"] = { inv = { 13, 21 } }, onehand = { inv = { 13, 21 } }, ["one-hand"] = { inv = { 13, 21 } },
  offhand = { inv = { 14, 22, 23 } }, ["off-hand"] = { inv = { 14, 22, 23 } },
  head = { inv = { 1 } }, helm = { inv = { 1 } }, neck = { inv = { 2 } }, amulet = { inv = { 2 } }, necklace = { inv = { 2 } },
  shoulder = { inv = { 3 } }, shoulders = { inv = { 3 } }, back = { inv = { 16 } }, cloak = { inv = { 16 } }, cape = { inv = { 16 } },
  chest = { inv = { 5, 20 } }, robe = { inv = { 20 } }, wrist = { inv = { 9 } }, bracers = { inv = { 9 } }, bracer = { inv = { 9 } },
  hands = { inv = { 10 } }, gloves = { inv = { 10 } }, waist = { inv = { 6 } }, belt = { inv = { 6 } },
  legs = { inv = { 7 } }, pants = { inv = { 7 } }, leggings = { inv = { 7 } }, feet = { inv = { 8 } }, boots = { inv = { 8 } },
  ring = { inv = { 11 } }, rings = { inv = { 11 } }, finger = { inv = { 11 } }, trinket = { inv = { 12 } }, trinkets = { inv = { 12 } },
  recipe = { cls = 9 }, recipes = { cls = 9 }, pattern = { cls = 9 }, plans = { cls = 9 }, formula = { cls = 9 },
}
-- dungeon nicknames: the start of the instance name they stand for
local NICK = {
  rfc = "ragefire", wc = "wailing", dm = "deadmines", vc = "deadmines", sfk = "shadowfang", bfd = "blackfathom",
  stocks = "stormwind stockade", stockades = "stormwind stockade", gnomer = "gnomeregan", rfk = "razorfen kraul",
  sm = "scarlet", gy = "scarlet monastery - grave", lib = "scarlet monastery - lib", arm = "scarlet monastery - arm",
  cath = "scarlet monastery - cath", rfd = "razorfen downs", ulda = "uldaman", zf = "zul'farrak", mara = "maraudon",
  st = "sunken", brd = "blackrock depths", lbrs = "lower blackrock", ubrs = "upper blackrock", dme = "dire maul (east",
  dmw = "dire maul (west", dmn = "dire maul (north", scholo = "scholomance", strat = "stratholme", mc = "molten core",
  ony = "onyxia", bwl = "blackwing", zg = "zul'gurub", aq20 = "ruins of ahn", aq40 = "temple of ahn", naxx = "naxxramas",
  rol = "ruins of lordaeron", hot = "hall of thanes",
}
Loot.KIND_WORDS, Loot.NICK = KIND_WORDS, NICK

-- The dungeon finder over the list: a nickname (sfk, brd), a level (30: dungeons for level 30), "raid", or words
-- in the name ("monastery lib").
function Loot.MatchInstance(inst, text)
  local t = lower(text):gsub("^%s+", ""):gsub("%s+$", "")
  if t == "" then return true end
  local name = lower(inst.name)
  if NICK[t] then return name:sub(1, #NICK[t]) == NICK[t] end
  for w in t:gmatch("%S+") do
    local n = tonumber(w)
    if n then
      if not (inst.min > 0 and n >= inst.min and n <= inst.max) then return false end
    elseif w == "raid" or w == "raids" then
      if inst.kind ~= "r" then return false end
    elseif w == "dungeon" or w == "dungeons" then
      if inst.kind == "r" then return false end
    elseif not name:find(w, 1, true) then
      return false
    end
  end
  return true
end

-- A search as checks: stat words (agility, "spell power"), kinds (staff, mail, ring, 2h, recipe), a dungeon nickname
-- (sfk, brd), a level cap ("<25" or "lvl 25": usable by then) and plain words (in the item's, boss's or dungeon's name).
function Loot.ParseQuery(text)
  local t = " " .. lower(text) .. " "
  local p = { stats = {}, kinds = {}, words = {} }
  for phrase, k in pairs(STAT_PAIRS) do
    if t:find(" " .. phrase .. " ", 1, true) then p.stats[#p.stats + 1] = k; t = t:gsub(" " .. phrase:gsub("%p", "%%%0") .. " ", " ") end
  end
  t = t:gsub("[<]=?%s*(%d+)", function(n) p.maxReq = tonumber(n) return " " end)
  t = t:gsub("lvl%s*(%d+)", function(n) p.maxReq = tonumber(n) return " " end)
  t = t:gsub("level%s+(%d+)", function(n) p.maxReq = tonumber(n) return " " end)
  for w in t:gmatch("%S+") do
    local bare = w:gsub("^%+", "")
    if STAT_WORDS[bare] then p.stats[#p.stats + 1] = STAT_WORDS[bare]
    elseif KIND_WORDS[w] then p.kinds[#p.kinds + 1] = KIND_WORDS[w]
    elseif NICK[w] then p.inst = NICK[w]
    else p.words[#p.words + 1] = w end
  end
  return p
end

local function kindOk(it, k)
  if k.cls then return it.cls == k.cls end
  if k.a then return it.cls == 4 and it.sub == k.a and it.inv ~= 16 end
  if k.w then
    if it.cls ~= 2 then return false end
    for _, s in ipairs(k.w) do if it.sub == s then return true end end
    return false
  end
  for _, i in ipairs(k.inv or {}) do if it.inv == i then return true end end
  return false
end

-- Search all loot. Best items first (the stat you asked for, highest first), at most `max`.
function Loot.Search(text, f, max)
  local p = type(text) == "table" and text or Loot.ParseQuery(text)
  if #p.words == 0 and #p.stats == 0 and #p.kinds == 0 and not p.inst and not p.maxReq then return {} end
  local out, seen = {}, {}
  for _, e in ipairs(Loot.All()) do
    local it = Loot.Item(e.row.id)
    if it and Loot.Passes(it, f) then
      local ok = true
      for _, s in ipairs(p.stats) do if not it.stats[s] then ok = false break end end
      if ok then for _, k in ipairs(p.kinds) do if not kindOk(it, k) then ok = false break end end end
      if ok and p.maxReq and (it.req or 0) > p.maxReq then ok = false end
      if ok and p.inst and lower(e.inst.name):sub(1, #p.inst) ~= p.inst then ok = false end
      if ok and #p.words > 0 then
        local hay = lower(it.name) .. " " .. lower(e.boss or "trash mobs") .. " " .. lower(e.inst.name)
        for _, w in ipairs(p.words) do if not hay:find(w, 1, true) then ok = false break end end
      end
      local key = e.row.id .. ":" .. e.inst.id .. ":" .. (e.boss or "")
      if ok and not seen[key] then
        seen[key] = true
        out[#out + 1] = e
      end
    end
  end
  local function score(it)
    local s = 0
    for _, k in ipairs(p.stats) do s = s + (it.stats[k] or 0) end
    return s
  end
  table.sort(out, function(a, b)
    local x, y = Loot.Item(a.row.id), Loot.Item(b.row.id)
    if #p.stats > 0 then
      local sx, sy = score(x), score(y)
      if sx ~= sy then return sx > sy end
    end
    if x.q ~= y.q then return x.q > y.q end
    if x.ilvl ~= y.ilvl then return x.ilvl > y.ilvl end
    return x.name < y.name
  end)
  local more = #out > (max or 200)
  while #out > (max or 200) do out[#out] = nil end
  return out, more
end

-- Whether you have the item: worn, in your bags or (once you opened it this session) your bank. Never saved.
function Loot.Have(id)
  if IsEquippedItem and IsEquippedItem(id) then return true end
  local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or (GetItemCount and GetItemCount(id, true))
  return (tonumber(count) or 0) > 0
end

------------------------------------------------------------------------
-- Clicks: shift links the item in chat, ctrl tries it on. Only the game's own links work in chat (the server drops
-- self-built ones), so an item the game hasn't loaded yet is asked for and linked once it is there.
-- The retry is adapted from OneForAll (Forever) 6.2.13, UI/DungeonHelpers.lua (GPL-3.0).
------------------------------------------------------------------------
local function itemLink(id)
  local _, link = (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)
  return link
end

local function whenLoaded(id, fn)
  local link = itemLink(id)
  if link then fn(link) return end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local tries = 0
  local function again()
    tries = tries + 1
    local l = itemLink(id)
    if l then fn(l) elseif tries < 10 then C_Timer.After(0.2, again) end
  end
  C_Timer.After(0.2, again)
end

function Loot.Click(id)
  local link = IsModifiedClick and IsModifiedClick("CHATLINK") or IsShiftKeyDown()
  if link then
    whenLoaded(id, function(l)
      if ChatEdit_InsertLink and ChatEdit_InsertLink(l) then return end
      if ChatFrame_OpenChat then ChatFrame_OpenChat(l) end
    end)
    return true
  end
  if (IsModifiedClick and IsModifiedClick("DRESSUP")) or IsControlKeyDown() then
    whenLoaded(id, function(l)
      if DressUpItemLink then pcall(DressUpItemLink, l) elseif DressUpLink then pcall(DressUpLink, l) end
    end)
    return true
  end
  return false
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------
local T = app.T or UI.MakeTheme({ 1.0, 0.824, 0.0 })
local W, H = 970, 560
local LEFT_W, MID_W, ROW_H, SEARCH_ROW_H = 260, 255, 36, 50
local win
local state -- EverlookDBSettings.loot

local function S()
  local s = EverlookDBSettings
  if type(s) ~= "table" then return {} end
  if type(s.loot) ~= "table" then s.loot = {} end
  return s.loot
end

local function rgba(c) return c[1], c[2], c[3], c[4] or 1 end

local function qualityColor(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  local fallback = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
  local f = fallback[q] or fallback[1]
  return f[1], f[2], f[3]
end

local function itemIcon(id)
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
  if not icon and GetItemIcon then icon = GetItemIcon(id) end
  return icon or 134400
end

-- a list of clickable rows on a scroll page; rows are reused
local function List(parent)
  local scroll = UI.ScrollPage(parent)
  local l = { scroll = scroll, child = scroll.child, rows = {}, used = 0 }
  function l:Begin() self.used = 0; self.y = 0 end
  function l:Row(h)
    self.used = self.used + 1
    local r = self.rows[self.used]
    if not r then
      r = CreateFrame("Button", nil, self.child)
      r.hl = U.Round(r, 4, "BACKGROUND")
      r.hl:SetAllPoints(r)
      r.hl:Hide()
      r.bar = U.Solid(r, "ARTWORK", rgba(T.accent))
      r.bar:SetWidth(2)
      r.bar:SetPoint("TOPLEFT", 0, -6)
      r.bar:SetPoint("BOTTOMLEFT", 0, 6)
      r.text = UI.Text(r, T.font, T.text)
      r.text:SetWordWrap(false)
      r.sub = UI.Text(r, T.fontSmall, T.muted)
      r.sub:SetWordWrap(false)
      r.where = UI.Text(r, T.fontSmall, T.muted)
      r.where:SetWordWrap(false)
      r.right = UI.Text(r, T.fontSmall, T.muted)
      r.right:SetJustifyH("RIGHT")
      r.right:SetWordWrap(false)
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.have = r:CreateTexture(nil, "OVERLAY")
      r.have:SetSize(12, 12)
      r.isLootRow = true -- its tooltip says where the item drops itself
      r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      r:SetScript("OnEnter", function(self)
        if not self.selected then self.hl:SetVertexColor(rgba(T.surfaceHi)); self.hl:Show() end
        if self.onEnter then self.onEnter(self) end
      end)
      r:SetScript("OnLeave", function(self)
        if not self.selected then self.hl:Hide() end
        GameTooltip:Hide()
      end)
      r:SetScript("OnClick", function(self, button) if self.onClick then self.onClick(self, button) end end)
      self.rows[self.used] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.y)
    r:SetPoint("RIGHT", self.child, "RIGHT", 0, 0)
    r:SetHeight(h)
    self.y = self.y + h
    r.onEnter, r.onClick, r.selected, r.header = nil, nil, false, nil
    r.hl:Hide(); r.bar:Hide(); r.icon:Hide(); r.have:Hide()
    if r.pin then r.pin:Hide() end
    if r.show then r.show:Hide() end
    if r.detailFont then U.SetFont(r.text, T.font); r.detailFont = nil end
    r.text:ClearAllPoints(); r.sub:ClearAllPoints(); r.right:ClearAllPoints(); r.where:ClearAllPoints()
    r.text:SetText(""); r.sub:SetText(""); r.right:SetText(""); r.where:SetText(""); r.where:Hide()
    r.text:SetTextColor(rgba(T.text))
    r.right:SetTextColor(rgba(T.muted)); r.right:SetWidth(0)
    r.sub:SetTextColor(rgba(T.muted))
    r.text:SetWordWrap(false)
    r:EnableMouse(true)
    r:Show()
    return r
  end
  function l:Select(r)
    r.selected = true
    r.hl:SetVertexColor(rgba(T.accentDim)); r.hl:Show(); r.bar:Show()
    r.text:SetTextColor(rgba(T.accent))
  end
  function l:Heading(text)
    local r = self:Row(26)
    r:EnableMouse(false)
    r.text:SetPoint("BOTTOMLEFT", 10, 4)
    r.text:SetText(text)
    r.text:SetTextColor(rgba(T.gold))
    return r
  end
  function l:Note(text)
    local r = self:Row(60)
    r:EnableMouse(false)
    r.text:SetPoint("TOPLEFT", 10, -8)
    r.text:SetPoint("RIGHT", -10, 0)
    r.text:SetWordWrap(true)
    r.text:SetText(text)
    r.text:SetTextColor(rgba(T.muted))
    return r
  end
  function l:End()
    for i = self.used + 1, #self.rows do self.rows[i]:Hide() end
    self.child:SetHeight(math.max(1, self.y))
    if self.scroll.UpdateBar then self.scroll.UpdateBar() end
  end
  function l:Top() if self.scroll.SetScroll then self.scroll.SetScroll(0) end end
  return l
end

local function panel(parent)
  local p = CreateFrame("Frame", nil, parent)
  p.eluiTheme = T
  p.bg = U.Round(p, 6, "BACKGROUND")
  p.bg:SetAllPoints(p)
  p.bg:SetVertexColor(rgba(T.card))
  return p
end

local function findInstance(id)
  for _, inst in ipairs(D.instances) do if inst.id == id then return inst end end
end

local function filters() local s = S(); return { mine = s.mine, slot = s.slot or "any", armor = s.armor or "any" } end

local function itemTooltip(row, r, inst, boss)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
  if not ok or GameTooltip:NumLines() == 0 then
    local it = Loot.Item(r.id)
    GameTooltip:AddLine(it and it.name or ("Item " .. r.id), qualityColor(it and it.q or 1))
  end
  GameTooltip:AddLine(" ")
  local where = boss or "Trash mobs"
  if r.npc and inst.names and inst.names[r.npc] then where = where .. " (likeliest from " .. inst.names[r.npc] .. ")" end
  GameTooltip:AddDoubleLine(where .. ", " .. inst.name, Loot.ChanceText(r), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddLine(Loot.ChanceNote(r), 0.6, 0.62, 0.68, true)
  if Loot.Have(r.id) then GameTooltip:AddLine("You have this one.", 0.38, 0.81, 0.53) end
  GameTooltip:AddLine("Shift-click: link in chat.  Ctrl-click: try it on.", 0.6, 0.62, 0.68)
  GameTooltip:Show()
end

-- `where` (search results): a third line with the boss and dungeon, as wide as the row
local function itemRow(list, r, inst, boss, sub, where)
  local it = Loot.Item(r.id)
  if not it then return end
  local row = list:Row(where and SEARCH_ROW_H or ROW_H)
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 8, 0)
  row.icon:SetTexture(itemIcon(r.id))
  row.icon:Show()
  row.right:SetPoint("RIGHT", -10, 0)
  row.right:SetWidth(70)
  row.right:SetText(Loot.ChanceText(r))
  row.right:SetTextColor(rgba(r.src == "e" and T.muted or T.text))
  row.text:SetPoint("TOPLEFT", 42, -4)
  row.text:SetPoint("RIGHT", row.right, "LEFT", -24, 0)
  row.text:SetText(it.name)
  row.text:SetTextColor(qualityColor(it.q))
  if where then
    row.sub:SetPoint("TOPLEFT", 42, -19)
    row.where:SetPoint("BOTTOMLEFT", 42, 5)
    row.where:SetPoint("RIGHT", -10, 0)
    row.where:SetText(where)
    row.where:Show()
  else
    row.sub:SetPoint("BOTTOMLEFT", 42, 5)
  end
  row.sub:SetPoint("RIGHT", row.right, "LEFT", -24, 0)
  row.sub:SetText(sub or Loot.Describe(it))
  if Loot.Have(r.id) then
    if UI.SetIcon(row.have, "check") then row.have:SetVertexColor(rgba(T.ok)) end
    row.have:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
  end
  row.onEnter = function(self) itemTooltip(self, r, inst, boss) end
  row.onClick = function() Loot.Click(r.id) end
end

local function countText(n, more) return more and ("more than " .. n) or tostring(n) end

------------------------------------------------------------------------
-- The Quests view: a dungeon's quests for you and what to do next for each (DungeonQuests.lua)
------------------------------------------------------------------------
local DQ = ns.DungeonQuests
local QUEST_STATE = {
  ready = { "Turn in", { 0.38, 0.81, 0.53 } },
  log = { "In your log", { 0.48, 0.70, 1 } },
  get = { "Pick up", { 1, 0.82, 0 } },
  later = { "Later", { 0.55, 0.58, 0.64 } },
}
local QUEST_ROW_H = 58

-- The plan for an instance's quests: todo, done, total, open (nil when there are no quest data for it).
function Loot.QuestPlan(inst)
  local d = DQ and inst and DQ.ForInstance(inst.name)
  if not d then return nil end
  local todo, done, total = DQ.Plan(d, DQ.ReadGame())
  return { d = d, todo = todo, done = done, total = total, open = DQ.Open(todo) }
end

local function pinButton(row)
  if not row.pin then
    row.pin = UI.Button(row, "Map", function(self) DQ.Pin(self.map, self.x, self.y, self.label) end, 60)
    row.pin:SetHeight(20)
    UI.Tooltip(row.pin, "Map", "Puts the spot on your world map (and in TomTom, if you have it).")
  end
  row.pin:ClearAllPoints()
  row.pin:SetPoint("BOTTOMRIGHT", -8, 8)
  return row.pin
end

-- quests unfolded in the list (by quest ID; for this session)
local expanded = {}

-- The whole quest under its card: what to do, your progress, where it starts and ends, and its chain step by step.
local function questDetail(L, t, g, to)
  local q, game = t.q, DQ.ReadGame()
  local lines = {}
  local function add(label, text) if text and text ~= "" then lines[#lines + 1] = "|cffe6e8ee" .. label .. "|r  " .. text end end
  add("What to do", q.goal)
  local obj = (t.state == "log" or t.state == "ready") and DQ.Objectives(t.id) or {}
  if #obj > 0 then add("Your progress", table.concat(obj, ", ")) end
  if g and g[1] ~= "" then add("Starts", g[1] .. (g[2] and (", %s %.1f, %.1f"):format(DQ.ZoneName(g[2]), g[3], g[4]) or "")) end
  if to and to[1] ~= "" then add("Turn in", to[1] .. (to[2] and (", %s %.1f, %.1f"):format(DQ.ZoneName(to[2]), to[3], to[4]) or "")) end
  if q.need then add("You'll need", (q.needHow and q.needHow ~= "") and q.needHow or q.need) end
  if t.chain and #t.chain > 1 then
    local steps = {}
    for k, id in ipairs(t.chain) do
      local name = DQ.Title(id, ns.DungeonData.quests[id])
      local mark = game.done(id) and "|cff62cf88done|r" or (k == t.step and "|cffffd200you're here|r") or nil
      steps[#steps + 1] = ("%d. %s%s"):format(k, name, mark and ("  " .. mark) or "")
    end
    add("The chain", "\n" .. table.concat(steps, "\n"))
  end
  local text = table.concat(lines, "\n")
  -- room for the wrapped text: about 75 characters a line in the right pane
  local n = 0
  for para in (text .. "\n"):gmatch("(.-)\n") do n = n + math.max(1, math.ceil(#para:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") / 75)) end
  local r = L:Row(n * 14 + 16)
  r:EnableMouse(false)
  r.text:SetPoint("TOPLEFT", 22, -4)
  r.text:SetPoint("RIGHT", -12, 0)
  r.text:SetWordWrap(true)
  r.text:SetJustifyH("LEFT")
  U.SetFont(r.text, T.fontSmall + 1)
  r.text:SetText(text)
  r.text:SetTextColor(rgba(T.muted))
  r.detailFont = true
end

local function questRow(L, t, game)
  local q = t.q
  local row = L:Row(QUEST_ROW_H)
  local look = QUEST_STATE[t.state]
  row.right:SetPoint("TOPRIGHT", -10, -8)
  row.right:SetWidth(90)
  row.right:SetText(look[1])
  row.right:SetTextColor(rgba(look[2]))
  row.text:SetPoint("TOPLEFT", 12, -7)
  row.text:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
  local lvl = (q[1] or 0) > 0 and ("  |cff8d94a3[%d]|r"):format(q[1]) or ""
  local stepText = t.steps > 1 and ("  |cff8d94a3step %d of %d|r"):format(t.step, t.steps) or ""
  row.text:SetText(DQ.Title(t.id, q) .. lvl .. stepText)
  -- where: turn it in, finish it, or who gives it and where they stand
  local g = DQ.Giver(q, game)
  local to = q.to -- who takes it back: { name, map, x, y }
  local toText = to and to[1] ~= "" and (" to %s%s"):format(to[1], to[2] and (", %s %.1f, %.1f"):format(DQ.ZoneName(to[2]), to[3], to[4]) or "") or ""
  local where
  if t.state == "ready" then where = "Done: turn it in" .. toText
  elseif t.state == "log" then
    local obj = DQ.Objectives(t.id)
    where = #obj > 0 and table.concat(obj, "  \194\183  ") or "In your quest log: finish it"
  else
    local from = g and g[1] ~= "" and ("from " .. g[1]) or "where it starts isn't known yet"
    local at = g and g[2] and (", %s %.1f, %.1f"):format(DQ.ZoneName(g[2]), g[3], g[4]) or ""
    where = (t.state == "later" and ("from level %d: "):format(q[2] or 0) or "") .. from .. at
  end
  row.sub:SetPoint("TOPLEFT", 12, -24)
  row.sub:SetPoint("RIGHT", -80, 0)
  row.sub:SetText(where)
  row.sub:SetTextColor(rgba(t.state == "later" and T.muted or T.text))
  -- what it leads to, and anything it needs that isn't an objective
  local names = {}
  for k, id in ipairs(t.finals) do
    if k > 2 then names[#names + 1] = ("+%d more"):format(#t.finals - 2) break end
    names[#names + 1] = DQ.Title(id, ns.DungeonData.quests[id])
  end
  local why = #names > 0 and ("Leads to " .. table.concat(names, ", ")) or (q.goal or "")
  if q.need then why = q.need .. (why ~= "" and ("  " .. why) or "") end
  row.where:SetPoint("TOPLEFT", 12, -40)
  row.where:SetPoint("RIGHT", -80, 0)
  row.where:SetText(why)
  row.where:Show()
  -- Map: to the giver for a quest to pick up, to whoever takes it back once you have it
  local spot = (t.state == "get" or t.state == "later") and g and g[2] and g
    or (t.state == "ready" or t.state == "log") and to and to[2] and to or nil
  if spot then
    local b = pinButton(row)
    b.map, b.x, b.y, b.label = spot[2], spot[3], spot[4], (spot[1] ~= "" and spot[1] or DQ.Title(t.id, q))
    b:Show()
  end
  -- Show: the quest in your quest log
  if t.state == "ready" or t.state == "log" then
    if not row.show then
      row.show = UI.Button(row, "Show", function(self)
        if not DQ.ShowInLog(self.id) then ns.app:Print("open your quest log to see it.") end
      end, 60)
      row.show:SetHeight(20)
      UI.Tooltip(row.show, "Show", "Opens your quest log on this quest.")
    end
    row.show:ClearAllPoints()
    if spot then row.show:SetPoint("RIGHT", row.pin, "LEFT", -4, 0) else row.show:SetPoint("BOTTOMRIGHT", -8, 8) end
    row.show.id = t.id
    row.show:Show()
    -- two buttons: the lines make room
    row.sub:SetPoint("RIGHT", spot and -140 or -80, 0)
    row.where:SetPoint("RIGHT", spot and -140 or -80, 0)
  end
  -- a click unfolds the whole quest under its card
  row.onClick = function()
    expanded[t.id] = not expanded[t.id] or nil
    Loot.Refresh()
  end
  row.onEnter = function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(DQ.Title(t.id, q), 1, 1, 1)
    if q.goal then GameTooltip:AddLine(q.goal, 0.9, 0.91, 0.93, true) end
    if q.needHow then GameTooltip:AddLine(q.needHow, 0.6, 0.62, 0.68, true) end
    GameTooltip:AddLine(expanded[t.id] and "Click to fold it." or "Click for the whole quest.", 0.55, 0.58, 0.64)
    GameTooltip:Show()
  end
  if expanded[t.id] then questDetail(L, t, g, to) end
end

local function refreshQuests(inst)
  local L = win.items
  local p = Loot.QuestPlan(inst)
  win.itemsTitle:SetText(inst.name)
  if not p then
    win.itemsSub:SetText("")
    L:Note("No quests known for this one yet.")
    return
  end
  local game = DQ.ReadGame()
  win.itemsSub:SetText(("%d of %d done"):format(p.done, p.total))
  -- the entrance, one click from your map
  local m, x, y = DQ.Entrance(p.d)
  if m then
    local r = L:Row(34)
    r.text:SetPoint("LEFT", 12, 0)
    r.text:SetPoint("RIGHT", -80, 0)
    r.text:SetText(("Entrance  |cff8d94a3%s %.1f, %.1f|r"):format(DQ.ZoneName(m), x, y))
    local b = pinButton(r)
    b:ClearAllPoints()
    b:SetPoint("RIGHT", -8, 0)
    b.map, b.x, b.y, b.label = m, x, y, inst.name .. " entrance"
    b:Show()
  end
  for _, t in ipairs(p.todo) do questRow(L, t, game) end
  if #p.todo == 0 then
    L:Note(p.total == 0 and "No quests for this dungeon on your side." or "You've done every quest for this dungeon.")
  end
end

-- The tabs over the right pane: Loot | Quests for the chosen dungeon (the same tab strip as an addon's page in the
-- home). Quests shows only for a dungeon with quests on your side, with how many you can do something about now.
local function paintTabs(inst, searching)
  local qp = inst and Loot.QuestPlan(inst)
  local onQuests = not searching and S().boss == "quests"
  local lt, qt = win.tabLoot, win.tabQuests
  lt.label:SetText("Loot")
  lt:FitWidth()
  lt:SetActive(not onQuests)
  local has = qp and qp.total > 0
  qt:SetShown(has and true or false)
  if has then
    qt.label:SetText("Quests")
    qt.value:SetText(qp.open > 0 and ("|cff" .. string.format("%02x%02x%02x", math.floor(T.accent[1] * 255 + 0.5), math.floor(T.accent[2] * 255 + 0.5), math.floor(T.accent[3] * 255 + 0.5)) .. qp.open .. "|r")
      or (qp.done == qp.total and "|cff62cf88done|r" or ""))
    qt.desc = ("%d to pick up, finish or turn in now; %d of %d done."):format(qp.open, qp.done, qp.total)
    qt:FitWidth()
    qt:SetActive(onQuests)
  end
  win.itemsTitle:ClearAllPoints()
  win.itemsTitle:SetPoint("LEFT", has and qt or lt, "RIGHT", 10, 1)
  win.itemsTitle:SetPoint("RIGHT", win.itemsSub, "LEFT", -10, 0)
end

local FOOT_TEXT = "Shift-click links an item, Ctrl-click tries it on. ~ marks an estimate."

local function refreshItems()
  local L, f, s = win.items, filters(), S()
  L:Begin()
  local query = U.Trim(win.search:GetText() or "")
  paintTabs(findInstance(s.instance) or D.instances[1], query ~= "")
  if query ~= "" then
    local hits, more = Loot.Search(query, f, 200)
    win.itemsTitle:SetText(("Search: %s"):format(query))
    win.foot:SetText(FOOT_TEXT .. "  Esc or the x in the box: back to the dungeon.")
    win.itemsSub:SetText(#hits == 0 and "Nothing found" or (countText(#hits, more) .. " drops"))
    for _, e in ipairs(hits) do
      local it = Loot.Item(e.row.id)
      itemRow(L, e.row, e.inst, e.boss, Loot.Describe(it), (e.boss or "Trash mobs") .. ", " .. e.inst.name)
    end
    if #hits == 0 then L:Note("No drop matches. Try fewer words, or clear the filters above. You can search by stat (agility, spell power), kind (staff, mail, ring, 2h, recipe), dungeon (sfk, brd) and level (<25).") end
    L:End()
    return
  end
  win.foot:SetText(FOOT_TEXT)
  local inst = findInstance(s.instance) or D.instances[1]
  local which = s.boss or 0
  if which == "quests" then refreshQuests(inst); L:End() return end
  local groups = {}
  if which == 0 then
    for _, b in ipairs(inst.bosses) do groups[#groups + 1] = { b[1], Loot.BossRows(inst, b) } end
    groups[#groups + 1] = { "Trash mobs", Loot.BossRows(inst) }
  elseif which == -1 then
    groups[1] = { "Trash mobs", Loot.BossRows(inst) }
  else
    local b = inst.bosses[which]
    if b then groups[1] = { b[1], Loot.BossRows(inst, b) } end
  end
  local shown, total = 0, 0
  for _, g in ipairs(groups) do
    local rows = {}
    for _, r in ipairs(g[2]) do
      total = total + 1
      local it = Loot.Item(r.id)
      if it and Loot.Passes(it, f) then rows[#rows + 1] = r end
    end
    if #rows > 0 and #groups > 1 then L:Heading(g[1]) end
    for _, r in ipairs(rows) do itemRow(L, r, inst, g[1] ~= "Trash mobs" and g[1] or nil) end
    shown = shown + #rows
  end
  win.itemsTitle:SetText(#groups == 1 and groups[1][1] or inst.name)
  win.itemsSub:SetText(total == 0 and "" or (shown == total and (shown .. " drops") or (shown .. " of " .. total .. " drops match the filters")))
  if total == 0 then
    L:Note("No loot list here yet. What players loot here fills it in.")
  elseif shown == 0 then
    L:Note("Nothing here matches the filters above.")
  end
  L:End()
end

local function refreshBosses()
  local L, s = win.bosses, S()
  local inst = findInstance(s.instance) or D.instances[1]
  L:Begin()
  local function add(label, idx, n)
    local r = L:Row(28)
    r.text:SetPoint("LEFT", 12, 0)
    r.text:SetPoint("RIGHT", -34, 0)
    r.text:SetText(label)
    r.right:SetPoint("RIGHT", -10, 0)
    r.right:SetText(n > 0 and n or "")
    if (s.boss or 0) == idx then L:Select(r) end
    r.onEnter = function(self) -- a name too long for the column: the whole name
      if not (self.text.IsTruncated and self.text:IsTruncated()) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:Show()
    end
    r.onClick = function() S().boss = idx; win.search:SetText(""); refreshBosses(); refreshItems(); win.items:Top() end
  end
  local all = 0
  for _, b in ipairs(inst.bosses) do all = all + #Loot.BossRows(inst, b) end
  local trash = #Loot.BossRows(inst)
  add("All loot", 0, all + trash)
  for i, b in ipairs(inst.bosses) do add(b[1], i, #Loot.BossRows(inst, b)) end
  if trash > 0 then add("Trash mobs", -1, trash) end
  L:End()
end

local function refreshInstances()
  local L, s = win.instances, S()
  L:Begin()
  local kind
  local find = win.find:GetText() or ""
  local shown = 0
  for _, inst in ipairs(D.instances) do
    if Loot.MatchInstance(inst, find) then
    shown = shown + 1
    if inst.kind ~= kind then
      kind = inst.kind
      L:Heading(kind == "r" and "Raids" or "Dungeons")
    end
    local r = L:Row(28)
    r.text:SetPoint("LEFT", 12, 0)
    r.text:SetPoint("RIGHT", -50, 0)
    r.text:SetText(inst.name)
    r.right:SetPoint("RIGHT", -10, 0)
    r.right:SetText(inst.min > 0 and (inst.min == inst.max and inst.min or (inst.min .. "-" .. inst.max)) or "")
    if inst.id == s.instance then L:Select(r) end
    r.onEnter = function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(inst.name, 1, 1, 1)
      local lv = inst.min > 0 and ("Level " .. (inst.min == inst.max and inst.min or (inst.min .. " to " .. inst.max))) or nil
      GameTooltip:AddLine((inst.kind == "r" and "Raid" or "Dungeon") .. (inst.players > 0 and (", " .. inst.players .. " players") or "")
        .. (lv and (", " .. lv:lower()) or ""), 0.6, 0.62, 0.68)
      if inst.forever == 1 then GameTooltip:AddLine("New in WoW Forever", 0.38, 0.81, 0.53) end
      GameTooltip:Show()
    end
    r.onClick = function()
      S().instance, S().boss = inst.id, 0
      win.search:SetText("")
      refreshInstances(); refreshBosses(); refreshItems(); win.items:Top(); win.bosses:Top()
    end
    end
  end
  if shown == 0 then L:Note("No dungeon by that name. Try a nickname (sfk, brd) or a level (30).") end
  L:End()
end

local function refreshFilters()
  local s = S()
  local function label(list, v) for _, o in ipairs(list) do if o.value == v then return o.text end end return list[1].text end
  win.slotValue:SetText(label(Loot.SLOTS, s.slot or "any"))
  win.armorValue:SetText(label(Loot.ARMORS, s.armor or "any"))
  win.mine.label:SetTextColor(rgba(s.mine and T.accent or T.text))
  win.mine.border:SetColor(rgba(s.mine and T.accent or T.border))
end

function Loot.Refresh()
  if not win or not ns.Main.IsShown() or not win:IsShown() then return end
  refreshFilters()
  refreshInstances()
  refreshBosses()
  refreshItems()
end

-- The Dungeons page of the main window (Main.lua): the search and filters on top, then three columns.
local function build(body)
  win = CreateFrame("Frame", "EverlookDBLootWindow", body)
  win.eluiTheme = T

  -- the night picture across the top (EverlookUI 25): a party walking into a torch-lit dungeon; low, the lists keep
  -- their room
  local bannerH = 0
  if UI.SetBanner then
    local banner = win:CreateTexture(nil, "ARTWORK")
    banner:SetPoint("TOPLEFT", 0, 0)
    local path = "Interface\\AddOns\\EverlookDB\\Media\\DungeonsBanner"
    bannerH = UI.SetBanner(banner, path, math.max(400, body:GetWidth() or 900), 90) + 8
    win:HookScript("OnSizeChanged", function(_, w) if w and w > 2 then UI.SetBanner(banner, path, w, 90) end end)
    win.banner = banner
  end

  -- A search box: a muted hint while empty, a magnifier, and an x at the right end that clears it (Esc does the same:
  -- an open filter list closes first, then the text clears, then the box lets go).
  local function searchBox(parent, width, hintText, xTitle, xText, onChange)
    local box = UI.EditBox(parent, width, 26)
    local hint = UI.Text(box, T.font, T.muted)
    hint:SetPoint("LEFT", 26, 0)
    hint:SetPoint("RIGHT", -24, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetText(hintText)
    local icon = box:CreateTexture(nil, "OVERLAY")
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", 8, 0)
    if UI.SetIcon(icon, "search") then icon:SetVertexColor(rgba(T.muted)) end
    box:SetTextInsets(26, 24, 0, 0)
    local x = CreateFrame("Button", nil, box)
    x:SetSize(22, 22)
    x:SetPoint("RIGHT", -2, 0)
    local cx = UI.Text(x, T.font, T.muted)
    cx:SetPoint("CENTER")
    cx:SetText("x")
    x:SetScript("OnEnter", function(self)
      cx:SetTextColor(rgba(T.text))
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(xTitle, 1, 1, 1)
      GameTooltip:AddLine(xText, 0.6, 0.62, 0.68, true)
      GameTooltip:Show()
    end)
    x:SetScript("OnLeave", function() cx:SetTextColor(rgba(T.muted)); GameTooltip:Hide() end)
    x:SetScript("OnClick", function() box:SetText("") end)
    x:Hide()
    box.clearX = x
    box:SetScript("OnTextChanged", function(self)
      local empty = self:GetText() == ""
      hint:SetShown(empty)
      x:SetShown(not empty)
      if win:IsShown() then onChange() end
    end)
    box:SetScript("OnEscapePressed", function(self)
      if UI.PopupEscape and UI.PopupEscape() then return end
      if self:GetText() ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    return box
  end

  -- the dungeon finder, over the dungeon list: narrows the list; Enter opens the first one left
  local find = searchBox(win, LEFT_W, "Find a dungeon: sfk, 30, raid", "Clear", "Shows every dungeon again. Esc does the same.",
    function() refreshInstances(); win.instances:Top() end)
  find:SetPoint("TOPLEFT", 0, -2 - bannerH)
  find:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    local text = self:GetText()
    if text == "" then return end
    for _, inst in ipairs(D.instances) do
      if Loot.MatchInstance(inst, text) then
        local s = S()
        if s.instance ~= inst.id then s.instance, s.boss = inst.id, 0 end
        win.search:SetText("")
        refreshInstances(); refreshBosses(); refreshItems(); win.items:Top(); win.bosses:Top()
        return
      end
    end
  end)
  win.find = find

  local mine = UI.Button(win, "My class", function()
    S().mine = not S().mine
    refreshFilters(); refreshItems()
  end, 100)
  mine:SetPoint("LEFT", find, "RIGHT", 8, 0)
  UI.Tooltip(mine, "My class", "Only what your class can wear and use: its armor type, weapons it can learn, and items made for it.")
  win.mine = mine

  local armorB, armorV = UI.DropButton(win, T, 120)
  armorB:SetPoint("LEFT", mine, "RIGHT", 8, 0)
  armorB:SetScript("OnClick", function(self)
    UI.OpenPopup(self, Loot.ARMORS, S().armor or "any", function(v) S().armor = v; refreshFilters(); refreshItems() end)
  end)
  win.armorValue = armorV

  local slotB, slotV = UI.DropButton(win, T, 190)
  slotB:SetPoint("LEFT", armorB, "RIGHT", 8, 0)
  slotB:SetScript("OnClick", function(self)
    UI.OpenPopup(self, Loot.SLOTS, S().slot or "any", function(v) S().slot = v; refreshFilters(); refreshItems() end)
  end)
  win.slotValue = slotV

  local clear = UI.Button(win, "Clear", function()
    local s = S()
    s.mine, s.slot, s.armor = nil, nil, nil
    win.search:SetText("")
    find:SetText("")
    refreshFilters(); refreshInstances(); refreshItems()
  end, 70)
  clear:SetPoint("LEFT", slotB, "RIGHT", 8, 0)
  UI.Tooltip(clear, "Clear", "Clears both searches and the filters.")

  -- three columns: dungeons, bosses (and the dungeon's quests), items
  local top, bottom = -38 - bannerH, 20
  local left = panel(win)
  left:SetPoint("TOPLEFT", 0, top)
  left:SetPoint("BOTTOMLEFT", 0, bottom)
  left:SetWidth(LEFT_W)
  win.instances = List(left)
  win.instances.scroll:SetPoint("TOPLEFT", 4, -4)
  win.instances.scroll:SetPoint("BOTTOMRIGHT", -18, 4)

  local mid = panel(win)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  mid:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 8, 0)
  mid:SetWidth(MID_W)
  win.bosses = List(mid)
  win.bosses.scroll:SetPoint("TOPLEFT", 4, -4)
  win.bosses.scroll:SetPoint("BOTTOMRIGHT", -18, 4)

  local right = panel(win)
  right:SetPoint("TOPLEFT", mid, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", 0, bottom)
  -- Loot | Quests tabs on top, then what's shown (muted) and its count on the right
  local strip = UI.TabStrip(right, T)
  strip:SetPoint("TOPLEFT", 4, -2)
  strip:SetPoint("TOPRIGHT", -4, -2)
  win.tabs = strip
  win.tabLoot = UI.Tab(strip, T, function()
    local s = S()
    if s.boss == "quests" then s.boss = 0 end
    -- from a search: the dungeon's loot (the tab goes somewhere, it never just sits there)
    if win.search:GetText() ~= "" then win.search:SetText("") end
    refreshBosses(); refreshItems(); win.items:Top()
  end)
  win.tabLoot:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 0, 0)
  win.tabQuests = UI.Tab(strip, T, function()
    S().boss = "quests"
    win.search:SetText("")
    refreshBosses(); refreshItems(); win.items:Top()
  end)
  win.tabQuests:SetPoint("BOTTOMLEFT", win.tabLoot, "BOTTOMRIGHT", 0, 0)
  win.itemsSub = UI.Text(strip, T.fontSmall, T.muted)
  win.itemsSub:SetPoint("RIGHT", strip, "RIGHT", -10, 1)
  win.itemsSub:SetJustifyH("RIGHT")
  win.itemsSub:SetWordWrap(false)
  win.itemsTitle = UI.Text(strip, T.font, T.muted)
  win.itemsTitle:SetPoint("LEFT", win.tabLoot, "RIGHT", 10, 1)
  win.itemsTitle:SetPoint("RIGHT", win.itemsSub, "LEFT", -10, 0)
  win.itemsTitle:SetWordWrap(false)
  -- the loot search, over the loot: all dungeons' drops by name, stat, kind, nickname and level
  local search = searchBox(right, 200, "Search all loot: agility staff, sfk ring", "Clear the search",
    "Back to the dungeon you were on. Esc does the same.", function() refreshItems(); win.items:Top() end)
  search:SetPoint("TOPLEFT", 6, -36)
  search:SetPoint("TOPRIGHT", -6, -36)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  win.search, win.searchClear = search, search.clearX
  local body = CreateFrame("Frame", nil, right)
  body.eluiTheme = T
  body:SetPoint("TOPLEFT", 4, -66)
  body:SetPoint("BOTTOMRIGHT", -4, 4)
  win.items = List(body)

  -- how to click (the credit for the drop chances ForeverDB.net's players measured is in the window's footer)
  local foot = UI.Text(win, T.fontSmall, T.muted)
  foot:SetPoint("BOTTOMLEFT", 2, 2)
  foot:SetText(FOOT_TEXT)
  win.foot = foot

  win:SetScript("OnShow", function() Loot.Refresh() end)
  -- bags changed (the ticks) or items the game just loaded (names, icons): one redraw a moment later, not one each
  win:SetScript("OnEvent", function(self)
    if not self:IsShown() or self.redraw then return end
    self.redraw = true
    C_Timer.After(0.3, function() self.redraw = nil; if self:IsShown() then refreshItems() end end)
  end)
  win:RegisterEvent("BAG_UPDATE_DELAYED")
  win:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  -- quests accepted, finished and turned in: the Quests view follows
  win:RegisterEvent("QUEST_LOG_UPDATE")
  win:RegisterEvent("QUEST_TURNED_IN")
  -- Esc on the window: a search ends first (back to the dungeon you were on), then the box lets go; only then does
  -- the window close
  win.escape = function()
    if search:GetText() ~= "" then search:SetText(""); search:ClearFocus() return true end
    if find:GetText() ~= "" then find:SetText(""); find:ClearFocus() return true end
    if search:HasFocus() then search:ClearFocus() return true end
    if find:HasFocus() then find:ClearFocus() return true end
  end
  return win
end

local Main = ns.Main
Main.AddPage("dungeons", {
  title = "Dungeons", icon = "bag",
  subtitle = "What drops where in WoW Forever's dungeons and raids, and their quests.",
  footer = D.credit or "",
  build = build,
  show = function() Loot.Refresh() end,
  escape = function() return win and win.escape and win.escape() end,
})

-- Opens the main window on the dungeons; `text` fills the search box ("/edb loot vancleef").
function Loot.Open(text)
  Main.Frame()
  local s = S()
  if not findInstance(s.instance) then s.instance = D.instances[1] and D.instances[1].id end
  -- in a dungeon, open on it
  local _, kind, _, _, _, _, _, mapID = GetInstanceInfo()
  if (kind == "party" or kind == "raid") and mapID and not text then
    for _, inst in ipairs(D.instances) do
      if inst.map == mapID then s.instance, s.boss = inst.id, 0 break end
    end
  end
  Main.Open("dungeons")
  win.search:SetText(text or "")
  Loot.Refresh()
end

function Loot.IsShown() return win ~= nil and Main.IsShown() and Main.Current() == "dungeons" end

-- A dungeon by a loose name ("The Deadmines", "deadmines", "sunken"): the same name first, then one that has it.
local function normName(n) return ((n or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end
function Loot.FindInstance(name)
  local want = normName(name)
  if want == "" then return nil end
  for _, inst in ipairs(D.instances) do if normName(inst.name) == want then return inst end end
  for _, inst in ipairs(D.instances) do if normName(inst.name):find(want, 1, true) then return inst end end
  return nil
end

-- Opens the Dungeons page on dungeon `name` (nil: the one you're in, or the last one), on its Quests when view is
-- "quests" and it has some. EverlookDB Quests' "Dungeon quests" land here (EverlookUI's UI.OpenHomeDungeon).
function Loot.OpenDungeon(name, view)
  Loot.Open()
  local s = S()
  local inst = name and Loot.FindInstance(name)
  if inst then s.instance, s.boss = inst.id, 0 end
  inst = findInstance(s.instance)
  if view == "quests" and inst then
    local qp = Loot.QuestPlan(inst)
    if qp and qp.total > 0 then s.boss = "quests" end
  end
  Loot.Refresh()
  if win.items then win.items:Top() end
  return true
end

if UI.RegisterHome then
  UI.RegisterHome({ openDungeon = Loot.OpenDungeon, dungeonsShown = Loot.IsShown })
end

function Loot.Toggle()
  if Loot.IsShown() then Main.Frame():Hide() else Loot.Open() end
end

------------------------------------------------------------------------
-- Commands, the settings page, and "where does this drop" on item tooltips
------------------------------------------------------------------------
-- /edb loot [words] (registered in Options.lua, so a /reload after an update without a restart can say so)
function Loot.Command(rest)
  rest = U.Trim(rest or "")
  if rest == "" then Loot.Toggle() else Loot.Open(rest) end
end

app:Setting({
  key = "loottooltip", type = "bool", label = "Show where an item drops in its tooltip",
  desc = "Adds the dungeon bosses that drop it, with the chance, to every item's tooltip.",
  keywords = { "loot", "drops", "dungeon", "boss", "raid", "tooltip", "where", "atlas" },
  get = function() return EverlookDBSettings.lootTooltip ~= false end,
  set = function(v) EverlookDBSettings.lootTooltip = v and true or false end,
})

-- (its setting, loottooltip, is on the settings window's Options page: Options.lua)

local function addWhere(tooltip, id)
  if EverlookDBSettings == nil or EverlookDBSettings.lootTooltip == false then return end
  local owner = tooltip.GetOwner and tooltip:GetOwner()
  if type(owner) == "table" and owner.isLootRow then return end
  if issecretvalue and issecretvalue(id) then return end
  id = tonumber(id)
  if not id then return end
  local l = Loot.WhereDrops(id)
  if not l then return end
  for i = 1, math.min(3, #l) do
    local e = l[i]
    tooltip:AddDoubleLine((e.boss or "Trash mobs") .. ", " .. e.inst.name, Loot.ChanceText(e.row), 1, 0.82, 0, 0.85, 0.87, 0.9)
  end
  if #l > 3 then tooltip:AddLine(("and %d more places: /edb"):format(#l - 3), 0.6, 0.62, 0.68) end
end

Loot.AddWhere = addWhere

local function hookTooltips()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      if tooltip == GameTooltip or tooltip == ItemRefTooltip then
        pcall(addWhere, tooltip, data and data.id)
      end
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    local function onItem(tooltip)
      local _, link = tooltip:GetItem()
      local id = link and tonumber(link:match("item:(%d+)"))
      if id then pcall(addWhere, tooltip, id) end
    end
    GameTooltip:HookScript("OnTooltipSetItem", onItem)
    if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", onItem) end
  end
end
pcall(hookTooltips)
