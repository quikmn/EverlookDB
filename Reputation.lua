-- EverlookDB Collector: reputation. What gave reputation, so EverlookDB.com can show how to gain each faction.
--
--   rep.g     every reputation change, counted: "faction:amount:cause:standing:flags:bonus" -> times
--               faction   the faction id (from the reputation list), or "~Name" when the game doesn't list it
--               amount    the change the chat line gave (negative for a loss)
--               cause     what happened in the second or two around it: q<quest> a quest handed in,
--                         k<npc> a creature that died (its id from the unit's GUID at that moment), i<item> an item
--                         used from the bags, s<spell> a spell you cast (both only out of combat),
--                         u<map> nothing seen (the zone map, 0 unknown)
--               standing  1 (Hated) .. 8 (Exalted) after the change
--               flags     d your race has Diplomacy (Human), b the game marks the faction as having bonus rep,
--                         c Cenarion Favor was on you, r the line named a Recruit A Friend bonus, a account-wide
--               bonus     the "(+1.5 bonus)" part of the line, in tenths (0 when there is none)
--   rep.max   "faction:kind" -> the highest reputation value reached by a change of that kind (q, k, i, s, u):
--             where killing stops giving reputation shows up as a ceiling
--   rep.writ  Craftsman's Writ hand-ins: quest -> "npc:map:x:y" -> times (the NPC you handed it to, your spot on a
--             1% grid of the zone map)
--   rep.daily writ hand-ins per character and day as a count, never a date: "n:<writs that day>" -> days,
--             "2:<quest>" -> the same writ handed in twice in one day, and messages that refused one:
--             "f:<code>:<writs already handed in that day>:<this writ already today 1/0, - unknown>:<w writ, o other>"
--   rep.open  what a writ coin pouch or Sealed Writ gave when opened: item -> { n = opened, i = { [item] = { times,
--             quantity } }, c = { [currency] = { times, amount } }, m = copper, mn = times with money }
--
-- Only the game's chat lines and events; never the combat log. No GUID is saved, only the creature id in it. The
-- per-character day count lives in EverlookDBSettings (never uploaded) under a number made from the character, not
-- its name.

local ADDON, ns = ...
local ok, safe = ns.ok, ns.safe
if not ok or not safe then return end   -- EverlookDB.lua didn't load: nothing to record into
local G = ns.Guard
local function wrap(name, f) if G and G.wrap then return G.wrap(name, f) end return function(...) pcall(f, ...) end end

local BEFORE, AFTER = 1.5, 0.6   -- seconds around the chat line a cause may be
local RESOLVE = 0.7              -- the line is read this long after it came (UPDATE_FACTION and late events)
local OPEN_WINDOW = 3            -- seconds after opening a pouch that what arrives is its contents
local MAX_GAINS, MAX_TOPS, MAX_WRITS, MAX_SPOTS, MAX_DAILY = 2000, 600, 300, 8, 400
local MAX_OPENED, MAX_OPEN_ITEMS, MAX_OPEN_CURRENCIES = 24, 40, 8

local function isWrit(q) return q == 94004 or (q and q >= 94212 and q <= 94359) end
-- writ coin pouches and Sealed Journeyman's / Expert's / Artisan's Writs
local CONTAINERS = { [284583] = true, [284584] = true, [284585] = true, [284586] = true,
  [262888] = true, [262889] = true, [262890] = true }
local BUFFS = { [30754] = "c" }  -- Cenarion Favor (+25% Cenarion Circle)

local function call(f, ...) if type(f) == "function" then return safe(f, ...) end end
local function num(v) v = ok(v); return type(v) == "number" and v == v and v or nil end
local function str(v) v = ok(v); return type(v) == "string" and v ~= "" and v or nil end
local function size(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function bump(t, k, max)
  if t[k] or size(t) < max then t[k] = math.min((tonumber(t[k]) or 0) + 1, 1000000); return true end
end

local function data()
  if not ns.Ready or not ns.Ready() or ns.IsPaused() then return nil end
  local db = ns.Data()
  if type(db.rep) ~= "table" then db.rep = {} end
  local r = db.rep
  for _, k in ipairs({ "g", "max", "writ", "daily", "open" }) do
    if type(r[k]) ~= "table" then r[k] = {} end
  end
  return r
end
local function changed() if ns.Changed then ns.Changed() end end

---------------------------------------------------------------------------------------------------
-- The game's own chat formats as patterns: "Reputation with %s increased by %d. (+%.1f bonus)"

local function pattern(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  local out, i = {}, 1
  while i <= #fmt do
    local c = fmt:sub(i, i)
    local spec = c == "%" and fmt:match("^%%%d*%$?[%-%d%.]*[sdfg]", i)
    if spec then
      local conv = spec:sub(-1)
      out[#out + 1] = conv == "s" and "(.-)" or conv == "d" and "(%d+)" or "([%d%.,]+)"
      i = i + #spec
    elseif c == "%" then
      out[#out + 1] = "%%"
      i = i + (fmt:sub(i + 1, i + 1) == "%" and 2 or 1)
    elseif c:match("[%(%)%.%[%]%*%+%-%?%^%$]") then
      out[#out + 1] = "%" .. c; i = i + 1
    else
      out[#out + 1] = c; i = i + 1
    end
  end
  return "^" .. table.concat(out) .. "$"
end
ns.RepPattern = pattern

-- most specific first; fields: global name, sign, flags, what the captures after name and amount are
local LINES = {
  { "FACTION_STANDING_INCREASED_DOUBLE_BONUS", 1, "r", "rb" },
  { "FACTION_STANDING_INCREASED_ACH_BONUS_ACCOUNT_WIDE", 1, "a", "b" },
  { "FACTION_STANDING_INCREASED_ACH_BONUS", 1, "", "b" },
  { "FACTION_STANDING_INCREASED_BONUS", 1, "r", "r" },
  { "FACTION_STANDING_INCREASED_ACCOUNT_WIDE", 1, "a", "" },
  { "FACTION_STANDING_DECREASED_ACCOUNT_WIDE", -1, "a", "" },
  { "FACTION_STANDING_INCREASED", 1, "", "" },
  { "FACTION_STANDING_DECREASED", -1, "", "" },
  { "FACTION_STANDING_INCREASED_GENERIC_ACCOUNT_WIDE", 1, "a", nil },
  { "FACTION_STANDING_DECREASED_GENERIC_ACCOUNT_WIDE", -1, "a", nil },
  { "FACTION_STANDING_INCREASED_GENERIC", 1, "", nil },
  { "FACTION_STANDING_DECREASED_GENERIC", -1, "", nil },
}
local patterns
local function readLine(text)
  if not patterns then
    patterns = {}
    for _, l in ipairs(LINES) do
      local p = pattern(_G[l[1]])
      if p then patterns[#patterns + 1] = { p = p, sign = l[2], flags = l[3], extra = l[4] } end
    end
  end
  for _, l in ipairs(patterns) do
    local a, b, c, d = text:match(l.p)
    if a then
      local name, amount, bonus = a, nil, 0
      if l.extra then
        amount = tonumber(b)
        if not amount then return nil end
        local extras = { c, d }
        for i = 1, #l.extra do
          if l.extra:sub(i, i) == "b" then
            local v = tonumber((tostring(extras[i] or ""):gsub(",", ".")))
            bonus = v and math.floor(v * 10 + 0.5) or 0
          end
        end
        amount = amount * l.sign
      end
      return name, amount, l.flags, bonus, l.sign
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Factions: id, standing and value, from the reputation list

local function api(space, name) local t = _G[space]; return type(t) == "table" and t[name] or nil end

local function fromData(d)
  if type(d) ~= "table" then return nil end
  return { id = num(d.factionID), name = str(d.name), reaction = num(d.reaction), value = num(d.currentStanding),
    bonus = ok(d.hasBonusRepGain) == true }
end
local function fromInfo(name, _, standing, _, _, value, _, _, _, _, _, _, _, id, bonus)
  return { id = num(id), name = str(name), reaction = num(standing), value = num(value), bonus = ok(bonus) == true }
end

local function byIndex(i)
  local f = api("C_Reputation", "GetFactionDataByIndex")
  if f then return fromData(safe(f, i)) end
  if GetFactionInfo then return fromInfo(call(GetFactionInfo, i)) end
end
local function byID(id)
  local f = api("C_Reputation", "GetFactionDataByID")
  if f then return fromData(safe(f, id)) end
  if GetFactionInfoByID then return fromInfo(call(GetFactionInfoByID, id)) end
end

local names, values = nil, {}   -- name -> id (rebuilt after UPDATE_FACTION), id -> last value seen
local function scan()
  names = {}
  local f = api("C_Reputation", "GetNumFactions") or GetNumFactions
  local n = num(call(f)) or 0
  for i = 1, math.min(n, 500) do
    local d = byIndex(i)
    if d and d.id and d.name then
      names[d.name] = d.id
      if d.value then values[d.id] = d.value end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- What happened just now: quests handed in, creatures that died, items used, spells cast

local recent = { q = {}, k = {}, i = {}, s = {} }
local function remember(list, id)
  if not id then return end
  list[#list + 1] = { id = id, at = GetTime() }
  while #list > 12 do table.remove(list, 1) end
end
local function nearest(list, at)
  local best, bestD
  for _, e in ipairs(list) do
    local d = e.at - at
    if d >= -BEFORE and d <= AFTER and (not bestD or math.abs(d) < bestD) then best, bestD = e, math.abs(d) end
  end
  return best
end
local function inCombat()
  return (InCombatLockdown and InCombatLockdown()) or ok(call(UnitAffectingCombat, "player")) == true
end
-- your zone map and position on it (0..1); never a continent (EverlookDB.lua)
local function place() if type(C_Map) == "table" then return ns.Place() end end

-- -> cause, kind
local function cause(at, fighting)
  local e = nearest(recent.q, at)
  if e then return "q" .. e.id, "q" end
  e = nearest(recent.k, at)
  if e then return "k" .. e.id, "k" end
  if not fighting then   -- in a fight every attack is a spell: only out of combat does a spell or item explain it
    e = nearest(recent.i, at)
    if e then return "i" .. e.id, "i" end
    e = nearest(recent.s, at)
    if e then return "s" .. e.id, "s" end
  end
  return "u" .. (place() or 0), "u"
end

-- creatures by unit token, read while the GUID can be read; the id is all that is kept (in memory)
local tokens, dead, deadCount = {}, {}, 0
local nameIds, nameCount = {}, 0
local function usable(unit) return type(unit) == "string" and not (issecretvalue and issecretvalue(unit)) end
local function watched(unit)
  return unit == "target" or unit == "focus" or unit == "mouseover" or (type(unit) == "string" and unit:match("^nameplate%d+$") ~= nil)
end
local function readToken(unit)
  if not usable(unit) then return nil end
  local guid = str(call(UnitGUID, unit))
  if not guid then return tokens[unit] end   -- hidden for now: keep what was read before
  local kind, id = ns.GuidTypeID(guid)
  if kind == "Creature" or kind == "Vehicle" then
    tokens[unit] = { g = guid, id = id }
    local name = str(call(UnitName, unit))
    if name and not nameIds[name] then
      if nameCount >= 500 then nameIds, nameCount = {}, 0 end
      nameCount = nameCount + 1
    end
    if name then nameIds[name] = id end
  else
    tokens[unit] = nil
  end
  return tokens[unit]
end
local function checkDead(unit)
  if not watched(unit) or not usable(unit) then return end
  local t = tokens[unit] or readToken(unit)
  if not t or ok(call(UnitIsDead, unit)) ~= true then return end
  t = readToken(unit) or t
  if dead[t.g] then return end
  if deadCount >= 200 then
    local now = GetTime()
    for g, at in pairs(dead) do if now - at > 10 then dead[g] = nil; deadCount = deadCount - 1 end end
    if deadCount >= 200 then dead, deadCount = {}, 0 end
  end
  dead[t.g], deadCount = GetTime(), deadCount + 1
  remember(recent.k, t.id)
end

-- For EverlookDB.lua's boss kills: the creature id last seen under that name, and the creatures that died in the
-- last `secs` seconds, newest first (ids only, from memory)
function ns.CreatureByName(name) return type(name) == "string" and nameIds[name] or nil end
function ns.RecentDeaths(secs)
  local out, now = {}, GetTime()
  for i = #recent.k, 1, -1 do
    local e = recent.k[i]
    if now - e.at <= secs then out[#out + 1] = e.id end
  end
  return out
end

-- "Boar dies, you gain 85 experience.": the creature by its name, when it was seen
local XP_LINE, XP_RESTED
local function xpLine(text)
  text = str(text)
  if not text then return end
  XP_LINE = XP_LINE or pattern(_G.COMBATLOG_XPGAIN_FIRSTPERSON) or false
  XP_RESTED = XP_RESTED or pattern(_G.COMBATLOG_XPGAIN_EXHAUSTION1) or false
  local name = (XP_LINE and text:match(XP_LINE)) or (XP_RESTED and text:match(XP_RESTED))
  local id = name and nameIds[name]
  if not id then return end
  local last = recent.k[#recent.k]
  if last and last.id == id and GetTime() - last.at < 2 then return end
  remember(recent.k, id)
end

---------------------------------------------------------------------------------------------------
-- Reputation changes

local pending = {}
local function flagsNow(line, f)
  local set = {}
  for c in (line or ""):gmatch("%a") do set[c] = true end
  local _, race = call(UnitRace, "player")
  if race == "Human" then set.d = true end
  if f and f.bonus then set.b = true end
  local byPlayer, byUnit = api("C_UnitAuras", "GetPlayerAuraBySpellID"), api("C_UnitAuras", "GetUnitAuraBySpellID")
  for spell, c in pairs(BUFFS) do
    if (byPlayer and call(byPlayer, spell)) or (byUnit and call(byUnit, "player", spell)) then set[c] = true end
  end
  local out = {}
  for c in pairs(set) do out[#out + 1] = c end
  table.sort(out)
  return table.concat(out)
end

local function resolve(p)
  local r = data()
  if not r then return end
  if not names or not names[p.name] then scan() end
  local id = names[p.name]
  local f = id and byID(id)
  local amount = p.amount
  if not amount and f and f.value and values[id] then amount = f.value - values[id] end   -- a line without a number
  if f and f.value then values[id] = f.value end
  if not amount or amount == 0 then return end
  local faction = id and tostring(id) or ("~" .. p.name:gsub("[:%c]", ""):sub(1, 60))
  local why, kind = cause(p.at, p.fighting)
  local standing = f and f.reaction or 0
  local key = table.concat({ faction, amount, why, standing, flagsNow(p.flags, f), p.bonus or 0 }, ":")
  if bump(r.g, key, MAX_GAINS) then changed() end
  if f and f.value and amount > 0 then
    local top = faction .. ":" .. kind
    if (r.max[top] and f.value > r.max[top]) or (not r.max[top] and size(r.max) < MAX_TOPS) then r.max[top] = f.value end
  end
end

local function factionLine(text)
  text = str(text)
  if not text or not data() then return end
  local name, amount, flags, bonus = readLine(text)
  if not name then return end
  local p = { name = name, amount = amount, flags = flags, bonus = bonus, at = GetTime(), fighting = inCombat() }
  pending[#pending + 1] = p
  C_Timer.After(RESOLVE, wrap("timer:rep", function()
    for i, q in ipairs(pending) do if q == p then table.remove(pending, i); break end end
    resolve(p)
  end))
end

---------------------------------------------------------------------------------------------------
-- Craftsman's Writs: who takes each one, and how many a character hands in a day

local function npcOf(unit)
  local kind, id = ns.GuidTypeID(str(call(UnitGUID, unit)))
  if kind == "Creature" or kind == "Vehicle" then return id end
end

local function hash(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return h
end
-- this character's writs today, in EverlookDBSettings (never uploaded) under a number made from the character
local function today()
  local s = EverlookDBSettings
  if type(s) ~= "table" then return nil end
  local reset = num(call(GetQuestResetTime))
  if not reset then return nil end
  local day = math.floor((time() + reset) / 86400)
  local who = hash((str(call(UnitName, "player")) or "?") .. "-" .. (str(call(GetRealmName)) or "?"))
  s.writDays = type(s.writDays) == "table" and s.writDays or {}
  for k, v in pairs(s.writDays) do   -- other days are done with
    if type(v) ~= "table" or v.d ~= day then s.writDays[k] = nil end
  end
  local t = s.writDays[who]
  if not t then t = { d = day, n = 0, q = {} }; s.writDays[who] = t end
  return t
end

local writNpc, lastWrit   -- { q, id, at }: the hand-in window's NPC; { q, at }: a writ in the quest window
local function questWindow()
  local q = num(call(GetQuestID))
  if not isWrit(q) then return end
  lastWrit = { q = q, at = GetTime() }
  return q
end

local function writHandedIn(q)
  local r = data()
  if not r then return end
  local npc = (writNpc and writNpc.q == q and GetTime() - writNpc.at < 120) and writNpc.id or npcOf("npc") or 0
  writNpc = nil
  local map, x, y = place()
  local spot = npc .. ":" .. (map or 0)
  if x then spot = spot .. ":" .. math.floor(x * 100 + 0.5) .. ":" .. math.floor(y * 100 + 0.5) end
  if r.writ[q] or size(r.writ) < MAX_WRITS then
    r.writ[q] = type(r.writ[q]) == "table" and r.writ[q] or {}
    bump(r.writ[q], spot, MAX_SPOTS)
  end
  local t = today()
  if t then
    if t.n > 0 then
      local k = "n:" .. t.n
      r.daily[k] = (tonumber(r.daily[k]) or 0) - 1
      if r.daily[k] <= 0 then r.daily[k] = nil end
    end
    t.n = t.n + 1
    bump(r.daily, "n:" .. t.n, MAX_DAILY)
    t.q[q] = (t.q[q] or 0) + 1
    if t.q[q] == 2 then bump(r.daily, "2:" .. q, MAX_DAILY) end
  end
  changed()
end

-- messages that refuse a quest, by the game's own text (so in every language)
local REFUSALS = {
  ERR_QUEST_ALREADY_DONE_DAILY = "dd", NO_DAILY_QUESTS_REMAINING = "nd", ERR_QUEST_ALREADY_DONE = "ad",
  ERR_QUEST_ALREADY_ON = "ao", ERR_QUEST_LOG_FULL = "lf", ERR_QUEST_FAILED_LOW_LEVEL = "ll",
}
local DAILY_CODES = { dd = true, nd = true, td = true }
local refusals, tooMany
local function refusal(text)
  text = str(text)
  if not text or not data() then return end
  if not refusals then
    refusals = {}
    for global, code in pairs(REFUSALS) do
      if type(_G[global]) == "string" then refusals[_G[global]] = code end
    end
    tooMany = pattern(_G.ERR_QUEST_FAILED_TOO_MANY_DAILY_QUESTS_I) or false
  end
  local code = refusals[text] or (tooMany and text:match(tooMany) and "td")
  if not code then return end
  local w = lastWrit and GetTime() - lastWrit.at < 15 and lastWrit
  if not w and not DAILY_CODES[code] then return end   -- other refusals only matter around a writ
  local t = today()
  local before = t and t.n or "-"
  local same = (w and t) and (t.q[w.q] and 1 or 0) or "-"
  bump(data().daily, table.concat({ "f", code, before, same, w and "w" or "o" }, ":"), MAX_DAILY)
  changed()
end

---------------------------------------------------------------------------------------------------
-- What a writ coin pouch or Sealed Writ gave

local opening   -- { item, at, money, bags, i = {}, c = {}, loot }
local function bagCounts()
  local C = C_Container
  local slots = type(C) == "table" and C.GetContainerNumSlots or GetContainerNumSlots
  local info = type(C) == "table" and C.GetContainerItemInfo
  local itemAt = type(C) == "table" and C.GetContainerItemID or GetContainerItemID
  if not slots or not itemAt then return nil end
  local out = {}
  for bag = 0, 4 do
    for slot = 1, num(call(slots, bag)) or 0 do
      local id = num(call(itemAt, bag, slot))
      if id then
        local d = call(info, bag, slot)
        out[id] = (out[id] or 0) + (type(d) == "table" and num(d.stackCount) or 1)
      end
    end
  end
  return out
end

local function addTo(t, id, n, max)
  if not id or not n or n <= 0 then return end
  if not t[id] and size(t) >= max then return end
  t[id] = (t[id] or 0) + n
end

local function closeOpening()
  local o = opening
  opening = nil
  local r = data()
  if not o or not r then return end
  local money = num(call(GetMoney))
  money = (money and o.money) and money - o.money or 0
  if next(o.i) == nil and next(o.c) == nil and money <= 0 and o.bags then   -- nothing seen: what the bags gained
    local now = bagCounts()
    for id, n in pairs(now or {}) do
      if id ~= o.item and n > (o.bags[id] or 0) then addTo(o.i, id, n - (o.bags[id] or 0), MAX_OPEN_ITEMS) end
    end
  end
  if not r.open[o.item] and size(r.open) >= MAX_OPENED then return end
  local rec = type(r.open[o.item]) == "table" and r.open[o.item] or {}
  r.open[o.item] = rec
  rec.n = (tonumber(rec.n) or 0) + 1
  for kind, max in pairs({ i = MAX_OPEN_ITEMS, c = MAX_OPEN_CURRENCIES }) do
    for id, n in pairs(o[kind]) do
      rec[kind] = type(rec[kind]) == "table" and rec[kind] or {}
      local e = rec[kind][id]
      if type(e) == "table" then e[1], e[2] = e[1] + 1, e[2] + n
      elseif size(rec[kind]) < max then rec[kind][id] = { 1, n } end
    end
  end
  if money > 0 then rec.m, rec.mn = (tonumber(rec.m) or 0) + money, (tonumber(rec.mn) or 0) + 1 end
  changed()
end

local function used(bag, slot)
  local C = C_Container
  local itemAt = type(C) == "table" and C.GetContainerItemID or GetContainerItemID
  local id = num(call(itemAt, bag, slot))
  if not id or not data() then return end
  remember(recent.i, id)
  if not CONTAINERS[id] then return end
  if opening then closeOpening() end
  local o = { item = id, at = GetTime(), money = num(call(GetMoney)), bags = bagCounts(), i = {}, c = {} }
  opening = o
  C_Timer.After(OPEN_WINDOW, wrap("timer:open", function() if opening == o then closeOpening() end end))
end

local function openingNow() return opening and GetTime() - opening.at <= OPEN_WINDOW end

-- the loot window a pouch opens
local function lootOpened()
  if not openingNow() then return end
  opening.loot = true
  for slot = 1, num(call(GetNumLootItems)) or 0 do
    local link = str(call(GetLootSlotLink, slot))
    local _, _, qty = call(GetLootSlotInfo, slot)
    qty = num(qty) or 1
    local item, cur = link and tonumber(link:match("item:(%d+)")), link and tonumber(link:match("currency:(%d+)"))
    if item then addTo(opening.i, item, qty, MAX_OPEN_ITEMS) elseif cur then addTo(opening.c, cur, qty, MAX_OPEN_CURRENCIES) end
  end
end

local PUSHED, PUSHED_N
local function lootLine(text)
  text = str(text)
  if not text or not openingNow() or opening.loot then return end   -- a loot window was read already
  PUSHED = PUSHED or pattern(_G.LOOT_ITEM_PUSHED_SELF) or false
  PUSHED_N = PUSHED_N or pattern(_G.LOOT_ITEM_PUSHED_SELF_MULTIPLE) or false
  local link, n
  if PUSHED_N then link, n = text:match(PUSHED_N) end
  if not link and PUSHED then link, n = text:match(PUSHED), 1 end
  local id = link and tonumber(link:match("item:(%d+)"))
  if id then addTo(opening.i, id, tonumber(n) or 1, MAX_OPEN_ITEMS) end
end

local function currencyChanged(id, _, change)
  if not openingNow() or opening.loot then return end
  addTo(opening.c, num(id), num(change), MAX_OPEN_CURRENCIES)
end

---------------------------------------------------------------------------------------------------
-- Events and hooks

local function hook(t, name, fn)
  if type(t) == "table" and type(t[name]) == "function" and hooksecurefunc then hooksecurefunc(t, name, wrap("hook:rep", fn)) end
end
if type(C_Container) == "table" then hook(C_Container, "UseContainerItem", used) end
if not (type(C_Container) == "table" and C_Container.UseContainerItem == _G.UseContainerItem) then hook(_G, "UseContainerItem", used) end

local handlers = {
  CHAT_MSG_COMBAT_FACTION_CHANGE = factionLine,
  UPDATE_FACTION = function() names = nil end,
  QUEST_TURNED_IN = function(q)
    q = num(q)
    if not q or not data() then return end
    remember(recent.q, q)
    if isWrit(q) then writHandedIn(q) end
  end,
  QUEST_DETAIL = questWindow,
  QUEST_PROGRESS = questWindow,
  QUEST_COMPLETE = function()
    local q = questWindow()
    if q then writNpc = { q = q, id = npcOf("npc"), at = GetTime() } end
  end,
  UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spell)
    if unit == "player" then remember(recent.s, num(spell)) end
  end,
  UNIT_HEALTH = checkDead,
  PLAYER_TARGET_CHANGED = function() readToken("target") end,
  PLAYER_FOCUS_CHANGED = function() readToken("focus") end,
  UPDATE_MOUSEOVER_UNIT = function() readToken("mouseover") end,
  NAME_PLATE_UNIT_ADDED = readToken,
  NAME_PLATE_UNIT_REMOVED = function(unit) checkDead(unit); if usable(unit) then tokens[unit] = nil end end,
  CHAT_MSG_COMBAT_XP_GAIN = xpLine,
  UI_ERROR_MESSAGE = function(_, text) refusal(text) end,
  CHAT_MSG_SYSTEM = refusal,
  LOOT_OPENED = lootOpened,
  LOOT_CLOSED = function()
    if opening and opening.loot then
      local o = opening
      C_Timer.After(0.3, wrap("timer:open", function() if opening == o then closeOpening() end end))
    end
  end,
  CHAT_MSG_LOOT = lootLine,
  CURRENCY_DISPLAY_UPDATE = currencyChanged,
  PLAYER_LOGOUT = function() if opening then closeOpening() end end,
}
local f = CreateFrame("Frame")
for event in pairs(handlers) do pcall(f.RegisterEvent, f, event) end
f:SetScript("OnEvent", function(_, event, ...)
  if not ns.Ready or not ns.Ready() then return end
  local okRun, err = pcall(handlers[event], ...)
  if not okRun and G and G.note then G.note("rep:" .. event, err) end
end)

-- for /edb status and tests: changes counted, writs and pouches noted
function ns.RepStatus()
  local db = ns.Ready and ns.Ready() and ns.Data()
  local r = db and type(db.rep) == "table" and db.rep or {}
  local n = 0
  for _, v in pairs(type(r.g) == "table" and r.g or {}) do n = n + (tonumber(v) or 0) end
  return { changes = n, writs = size(type(r.writ) == "table" and r.writ or {}), opened = size(type(r.open) == "table" and r.open or {}) }
end
