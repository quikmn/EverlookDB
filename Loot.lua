-- EverlookDB: what drops where in WoW Forever's dungeons and raids, and what their quests give: the data as rows, the
-- class, armor and slot rules, the search, clicks on items, and "where does this drop" on item tooltips. The Dungeons
-- page (DungeonPage.lua) draws it. Data: LootData.lua (Quarry's tools/loot_addon_data.py) and RewardData.lua (its
-- tools/quest_reward_addon_data.py). Reads your bags only to tick what you already have.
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
  local s = D.items[id] or (ns.RewardData and ns.RewardData.items[id])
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

-- What an instance's quests give, for your side and class: rows { id, src = "q", quest = quest ID, pick = how many you
-- choose one from (nil: you just get it) }.
local rewards = setmetatable({}, { __mode = "k" })
function Loot.Rewards(inst)
  if rewards[inst] then return rewards[inst] end
  local out, seen = {}, {}
  local DQ, R = ns.DungeonQuests, ns.RewardData
  local d = DQ and R and DQ.ForInstance(inst.name)
  if not d then return out end
  local _, class = UnitClass("player")
  local me = { side = UnitFactionGroup("player") == "Horde" and 2 or 1, class = class }
  for _, chain in ipairs(d.chains) do
    if DQ.forYou(chain, me, ns.DungeonData.quests) then
      for _, q in ipairs(chain) do
        local s = not seen[q] and R.quests[q]
        seen[q] = true
        if s then
          local _, n = s:gsub("c%d+", "")
          for kind, id in s:gmatch("([cr])(%d+)") do
            out[#out + 1] = { id = tonumber(id), src = "q", quest = q, pick = kind == "c" and n > 1 and n or nil }
          end
        end
      end
    end
  end
  rewards[inst] = out
  return out
end

-- Everything you can get: { row, inst, boss = name or nil (trash) or, for a quest's reward, quest = its ID }, built on
-- first use.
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
  -- a quest that counts for several wings (Scarlet Monastery) is listed once
  local seen = {}
  for _, inst in ipairs(D.instances) do
    for _, r in ipairs(Loot.Rewards(inst)) do
      local key = r.quest .. ":" .. r.id
      if not seen[key] then
        seen[key] = true
        everything[#everything + 1] = { row = r, inst = inst, quest = r.quest }
      end
    end
  end
  return everything
end

-- A quest's name by its ID, in the game's language when it knows it.
function Loot.QuestName(id)
  local q = ns.DungeonData and ns.DungeonData.quests[id]
  return ns.DungeonQuests and ns.DungeonQuests.Title(id, q) or (q and q[4]) or ("quest " .. id)
end

-- "Edwin VanCleef, Deadmines", "Trash mobs, Deadmines" or "Quest: Red Silk Bandanas, Deadmines"
function Loot.Where(e)
  return (e.quest and ("Quest: " .. Loot.QuestName(e.quest)) or e.boss or "Trash mobs") .. ", " .. e.inst.name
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
  if r.src == "q" then return r.pick and ("Pick 1 of " .. r.pick) or "Reward" end
  if r.src == "p" then
    if (r.n or 0) < 30 then return ("%d of %d"):format(r.drops or 0, r.n or 0) end
    return pct(r.chance or 0)
  elseif r.src == "e" then return r.chance and ("~" .. pct(r.chance)) or "?"
  elseif r.chance then return pct(r.chance) end
  return "?"
end

-- Where a chance comes from, in words, for the tooltip.
function Loot.ChanceNote(r)
  if r.src == "q" then return r.pick and ("A quest reward: you pick one of " .. r.pick .. ".") or "A quest reward: you always get it." end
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
Loot.Lower = lower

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
        local hay = lower(it.name) .. " " .. lower(e.quest and ("quest reward " .. Loot.QuestName(e.quest)) or e.boss or "trash mobs") .. " " .. lower(e.inst.name)
        for _, w in ipairs(p.words) do if not hay:find(w, 1, true) then ok = false break end end
      end
      local key = e.row.id .. ":" .. e.inst.id .. ":" .. (e.quest or e.boss or "")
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
-- Tarnished Undermine Real: what it buys (LootData's reals: Quarry's tools/currency_addon_data.py)
------------------------------------------------------------------------
local realRows
-- The currency ({ id, name, icon, cap, earn, vendors, dungeons }) or nil when the data has none.
function Loot.Reals() return D.reals end

-- Everything sold for it, cheapest first: { id, n (Reals), gold (copper), src ("c" our players saw it, "g" EG Link's,
-- "e" an estimate), seen (players), vendor }, built on first use.
function Loot.RealRows()
  if realRows then return realRows end
  realRows = {}
  for _, v in ipairs(D.reals and D.reals.vendors or {}) do
    for _, s in ipairs(v.sells) do
      if Loot.Item(s[1]) then
        realRows[#realRows + 1] = { id = s[1], n = s[2], gold = s[3], src = s[4], seen = s[5], vendor = v }
      end
    end
  end
  table.sort(realRows, function(a, b) if a.n ~= b.n then return a.n < b.n end return a.id < b.id end)
  return realRows
end

-- How many Reals one run of the dungeon pays (low, high), or nil when it pays none; then how many of its bosses
-- players verified (their amounts count what players saw; the others the guide's rule) and how many bosses it has.
function Loot.RealsFor(inst)
  for _, d in ipairs(D.reals and D.reals.dungeons or {}) do
    if d[1] == inst.id then return d[2], d[3], d[4] or 0, d[5] or #(inst.bosses or {}) end
  end
end

-- What one boss gives a kill, as players saw it (verified: 2 or more agree): low, high, kills seen, players; nil else.
function Loot.RealsBoss(npc)
  local b = D.reals and D.reals.bosses and D.reals.bosses[npc]
  if b then return b[1], b[2], b[3], b[4] end
end

-- The run in words: "8 Reals a run, 6 of 8 bosses seen", "about 9 to 10 Reals a run, no boss seen yet";
-- "about" unless every boss was seen by players.
function Loot.RealsRunText(inst)
  local lo, hi, seen, bosses = Loot.RealsFor(inst)
  if not lo then return nil end
  local all = seen >= bosses and bosses > 0
  local n = lo == hi and (lo .. " Reals") or (lo .. " to " .. hi .. " Reals")
  local which = all and "every boss seen by players" or seen == 0 and "no boss seen by players yet"
    or (seen .. " of " .. bosses .. " bosses seen")
  return (all and "" or "about ") .. n .. " a run, " .. which, all
end

-- How many you have, from the game; nil when it doesn't say.
function Loot.RealsHave()
  local C, id = C_CurrencyInfo, D.reals and D.reals.id
  if not (id and type(C) == "table") then return nil end
  if C.GetCurrencyInfo then
    local ok, info = pcall(C.GetCurrencyInfo, id)
    if ok and type(info) == "table" and tonumber(info.quantity) then return tonumber(info.quantity) end
  end
  if C.GetCurrencyListSize and C.GetCurrencyListInfo then
    for i = 1, math.min(tonumber(C.GetCurrencyListSize()) or 0, 200) do
      local ok, info = pcall(C.GetCurrencyListInfo, i)
      if ok and type(info) == "table" and (info.currencyID == id or info.name == D.reals.name) then return tonumber(info.quantity) end
    end
    return 0
  end
end

-- Whether an item's stats are the ones your class looks for: more of them than of the others (stamina counts for
-- everyone). Gear without stats fits. Hybrids look for all of them.
local CLASS_STATS = {
  WARRIOR = { str = 1, agi = 1, attack_power = 1, crit = 1, hit = 1, defense = 1 },
  ROGUE = { str = 1, agi = 1, attack_power = 1, crit = 1, hit = 1 },
  HUNTER = { agi = 1, attack_power = 1, crit = 1, hit = 1, int = 1, mp5 = 1 },
  MAGE = { int = 1, spi = 1, spell_power = 1, crit = 1, hit = 1, mp5 = 1 },
  WARLOCK = { int = 1, spi = 1, spell_power = 1, crit = 1, hit = 1, mp5 = 1 },
  PRIEST = { int = 1, spi = 1, spell_power = 1, healing = 1, crit = 1, hit = 1, mp5 = 1 },
}
function Loot.Fits(it, file)
  if not file then file = playerClass() end
  local want = CLASS_STATS[file]
  if not want then return true end
  local yes, no = 0, 0
  for k, v in pairs(it.stats or {}) do
    if k ~= "sta" then if want[k] then yes = yes + v else no = no + v end end
  end
  return yes >= no
end

-- "about 13 runs" for what you still need (nil when you have enough), at lo Reals a run
function Loot.RunsFor(need, lo)
  if need <= 0 or not lo or lo <= 0 then return nil end
  local n = math.ceil(need / lo)
  return n == 1 and "about 1 run" or ("about " .. n .. " runs")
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

-- A dungeon by a loose name ("The Deadmines", "deadmines", "sunken"): the same name first, then one that has it.
local function normName(n) return ((n or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end
function Loot.FindInstance(name)
  local want = normName(name)
  if want == "" then return nil end
  for _, inst in ipairs(D.instances) do if normName(inst.name) == want then return inst end end
  for _, inst in ipairs(D.instances) do if normName(inst.name):find(want, 1, true) then return inst end end
  return nil
end

------------------------------------------------------------------------
-- Commands, the settings page, and "where does this drop" on item tooltips
------------------------------------------------------------------------
-- /edb loot [words] (registered in Options.lua, so a /reload after an update without a restart can say so)
function Loot.Command(rest)
  rest = U.Trim(rest or "")
  if rest == "" then Loot.Toggle("loot") else Loot.Open(rest) end
end

-- /edb quests, /edb dungeons
function Loot.QuestsCommand(rest)
  rest = U.Trim(rest or "")
  if rest == "" then Loot.Toggle("quests") else Loot.OpenDungeon(rest, "quests") end
end

app:Setting({
  key = "loottooltip", type = "bool", label = "Show where an item drops in its tooltip",
  desc = "Adds the dungeon bosses that drop it, with the chance, and the dungeon quests that give it to every item's tooltip.",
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
    tooltip:AddDoubleLine(Loot.Where(e), Loot.ChanceText(e.row), 1, 0.82, 0, 0.85, 0.87, 0.9)
  end
  if #l > 3 then tooltip:AddLine(("and %d more places: /edb"):format(#l - 3), 0.6, 0.62, 0.68) end
end

Loot.AddWhere = addWhere

-- The same places in the shared tooltip block of the EverlookDB addons (EverlookTooltip, carried by EverlookDB
-- Auctions, Crafting and Inventory), so they read as part of one tooltip instead of a loose line under the game's
-- (0.19.2): "Drops from Grubbis, Gnomeregan  4%". With Shift up to 3 places under "Comes from"; the short tooltip shows
-- the best one.
function Loot.WhereLabel(e)
  if e.quest then return Loot.Where(e) end
  return "Drops from " .. Loot.Where(e)
end
function Loot.WhereTip(t, ctx)
  if EverlookDBSettings == nil or EverlookDBSettings.lootTooltip == false then return end
  local tooltip = ctx.tooltip
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
  local owner = tooltip and tooltip.GetOwner and tooltip:GetOwner()
  if type(owner) == "table" and owner.isLootRow then return end
  local l = ctx.id and Loot.WhereDrops(ctx.id)
  if not l then return end
  local max = ctx.brief and 1 or 3
  for i = 1, math.min(max, #l) do
    t:Line(Loot.WhereLabel(l[i]), Loot.ChanceText(l[i].row))
  end
  if #l > max then
    if ctx.brief then t:More() else t:Text(nil, ("and %d more places: /edb"):format(#l - max), { color = { 0.6, 0.62, 0.68 } }) end
  end
end

local function hookTooltips()
  local Tip = LibStub and LibStub("EverlookTooltip-1", true)
  if Tip and Tip.Register then
    Tip:Register({ id = "EverlookDB.drops", kind = "item", order = (Tip.ORDER and Tip.ORDER.source) or 75, brief = true,
      add = function(t, ctx) pcall(Loot.WhereTip, t, ctx) end })
    return
  end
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
-- at login: the shared tooltip library comes with addons that load after this one
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    pcall(hookTooltips)
  end)
end
