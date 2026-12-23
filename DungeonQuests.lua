-- EverlookDB: the quests for each dungeon, for the Dungeons page (DungeonPage.lua shows them, DungeonRoute.lua puts them
-- in order): which of a dungeon's quests are for you (your side and class), how far you are, who gives and takes them,
-- and pins on the world map (and in TomTom, if you have it). Data: Dungeons.lua (ns.DungeonData, written by Quarry's
-- tools/dungeon_addon_data.py).
local ADDON, ns = ...

local Q = {}
ns.DungeonQuests = Q

local RANK = { ready = 1, log = 2, get = 3, later = 4 }

local function try(f, ...)
  if not f then return nil end
  local ok, a, b = pcall(f, ...)
  if ok then return a, b end
end

local function data() return ns.DungeonData end

-- The quest dungeon for a loot instance (by name: "The Deadmines" and "Deadmines" are the same).
local function norm(s) return ((s or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end
local byName
function Q.ForInstance(name)
  local D = data()
  if not D then return nil end
  if not byName then
    byName = {}
    for _, d in ipairs(D.dungeons) do byName[norm(d.name)] = d end
  end
  return byName[norm(name)]
end

-- A chain is for you when none of its quests is only for the other side, or only for other classes. Holiday quests
-- are left out: they are there only during the festival.
local function forYou(chain, game, quests)
  for _, id in ipairs(chain) do
    local q = quests[id]
    if q and q.event then return false end
    if q and q[3] ~= 0 and q[3] ~= game.side then return false end
    if q and q.class and game.class and not ("," .. q.class .. ","):find("," .. game.class .. ",", 1, true) then
      return false
    end
  end
  return true
end
Q.forYou = forYou

-- What to do next for dungeon d. game = { side, class, level, done(id), inLog(id), ready(id) }.
-- Returns the steps (chains that wait on the same step share one), how many chains you've finished, and how many
-- there are for you. Each step: { id, q, state = "ready" | "log" | "get" | "later", step, steps, finals = { ids } }.
function Q.Plan(d, game)
  local quests = data().quests
  local byStep, todo, done, total = {}, {}, 0, 0
  for _, chain in ipairs(d.chains) do
    if forYou(chain, game, quests) then
      total = total + 1
      -- the step after the furthest one you've done or have in your log (lead-ins are often skipped)
      local step, last, cur = nil, 0, nil
      for k, id in ipairs(chain) do
        if game.done(id) then last = k elseif game.inLog(id) then cur = k end
      end
      if cur and cur > last then step = cur
      elseif last < #chain then step = last + 1 end
      if not step then
        done = done + 1
      else
        local id = chain[step]
        local t = byStep[id]
        if not t then
          local q = quests[id] or {}
          local state
          if game.inLog(id) then state = game.ready(id) and "ready" or "log"
          elseif (q[2] or 0) > game.level then state = "later"
          else state = "get" end
          t = { id = id, q = q, state = state, step = step, steps = #chain, finals = {}, chain = chain }
          byStep[id] = t
          todo[#todo + 1] = t
        end
        local final = chain[#chain]
        if final ~= id then t.finals[#t.finals + 1] = final end
        if #chain > t.steps then t.steps = #chain end
      end
    end
  end
  table.sort(todo, function(a, b)
    if RANK[a.state] ~= RANK[b.state] then return RANK[a.state] < RANK[b.state] end
    if (a.q[2] or 0) ~= (b.q[2] or 0) then return (a.q[2] or 0) < (b.q[2] or 0) end
    return a.id < b.id
  end)
  return todo, done, total
end

-- How many steps you can take now (not "later").
function Q.Open(todo)
  local n = 0
  for _, t in ipairs(todo) do if t.state ~= "later" then n = n + 1 end end
  return n
end

-- quests turned in this session (QUEST_TURNED_IN): the done flag can lag a moment behind the event
local turnedIn = {}
local ev = CreateFrame("Frame")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:SetScript("OnEvent", function(_, _, id) if id then turnedIn[id] = true end end)

-- Where a map position is in the world (continent, x, y), for distances between zones; nil when the game can't say.
local worldCache = {}
local function world(map, x, y)
  if not (map and x and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local key = map .. ":" .. math.floor(x) .. ":" .. math.floor(y)
  local w = worldCache[key]
  if w == nil then
    local cont, pos = try(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
    local wx, wy
    if pos then
      if pos.GetXY then wx, wy = pos:GetXY() else wx, wy = pos.x, pos.y end
    end
    w = cont and wx and { cont, wx, wy } or false
    worldCache[key] = w
  end
  if w then return w[1], w[2], w[3] end
end

-- A fresh look at your quests: done (one call for the whole list), in your log, ready to turn in; and where you are.
function Q.ReadGame()
  local done = {}
  local QL = C_QuestLog or {}
  for _, id in ipairs(try(QL.GetAllCompletedQuestIDs) or {}) do done[id] = true end
  local faction = UnitFactionGroup("player")
  local _, class = UnitClass("player")
  local here
  local map = C_Map and try(C_Map.GetBestMapForUnit, "player")
  local pos = map and C_Map.GetPlayerMapPosition and try(C_Map.GetPlayerMapPosition, map, "player")
  if pos then
    local px, py
    if pos.GetXY then px, py = pos:GetXY() else px, py = pos.x, pos.y end
    if px then here = { "", map, px * 100, py * 100 } end   -- a place, as the route's: { name, uiMapID, x, y }
  end
  local inside = IsInInstance and IsInInstance() and GetInstanceInfo and GetInstanceInfo() or nil
  return {
    side = faction == "Horde" and 2 or 1,
    faction = faction,
    class = class,
    className = (UnitClass("player")),
    level = UnitLevel("player") or 1,
    here = here,
    inside = inside,
    world = world,
    done = function(id) return turnedIn[id] or done[id] or try(QL.IsQuestFlaggedCompleted, id) and true or false end,
    inLog = function(id)
      if QL.GetLogIndexForQuestID then return try(QL.GetLogIndexForQuestID, id) ~= nil end
      return try(QL.IsOnQuest, id) and true or false
    end,
    ready = function(id) return try(QL.IsComplete, id) and true or false end,
  }
end

local zoneNames = {}
function Q.ZoneName(map)
  if not zoneNames[map] then
    local info = C_Map and try(C_Map.GetMapInfo, map)
    if not (info and info.name) then return "map " .. map end
    zoneNames[map] = info.name
  end
  return zoneNames[map]
end

-- Where the entrance is: the game knows which zone a world position is in; the generated guess is the fallback.
function Q.Entrance(d)
  local w = d.world
  if w and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local map, pos = try(C_Map.GetMapPosFromWorldPos, w[1], CreateVector2D(w[2], w[3]))
    local info = map and try(C_Map.GetMapInfo, map)
    if pos and info and Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Zone then
      return map, pos.x * 100, pos.y * 100
    end
  end
  if d.door then return d.door[1], d.door[2], d.door[3] end
end

-- The pin we put on the map last: pinning the same spot again takes it off, and the map pin you had before ours
-- comes back. { map, x, y (0-100), label, game = the game's pin was set, uid = TomTom's, before = { map, x, y }
-- (0-1), tracked = the arrow followed that earlier pin }
local lastPin

-- the game's own map pin right now: { map, x, y } (0-1), or nil
local function userPin()
  if not (C_Map and C_Map.GetUserWaypoint) then return nil end
  if C_Map.HasUserWaypoint and not try(C_Map.HasUserWaypoint) then return nil end
  local p = try(C_Map.GetUserWaypoint)
  local pos = type(p) == "table" and p.position
  if not (pos and p.uiMapID) then return nil end
  local px, py = pos.x, pos.y
  if not px and pos.GetXY then px, py = pos:GetXY() end
  if not (px and py) then return nil end
  return { p.uiMapID, px, py }
end

-- is the pin on the map still ours? (you may have moved or removed it on the map since)
local function pinStands()
  local lp = lastPin
  if not lp then return false end
  if not lp.game then return lp.uid ~= nil end
  if not (C_Map and C_Map.GetUserWaypoint) then return true end
  local now = userPin()
  return now ~= nil and now[1] == lp.map and math.abs(now[2] - lp.x / 100) < 0.002 and math.abs(now[3] - lp.y / 100) < 0.002
end

-- Takes our last pin off the map again (and out of TomTom) and puts back the map pin from before it. Returns true
-- when there was one. quiet: no chat line.
function Q.Unpin(quiet)
  local lp = lastPin
  if not lp then return false end
  local stood = pinStands()
  lastPin = nil
  if lp.game and stood and C_Map and C_Map.ClearUserWaypoint then
    try(C_Map.ClearUserWaypoint)
    local b = lp.before
    if b and C_Map.SetUserWaypoint and UiMapPoint then
      pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(b[1], b[2], b[3]))
        if lp.tracked and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
      end)
    end
  end
  if lp.uid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, lp.uid) end
  if not quiet then
    ns.app:Print(("pin taken off: %s.%s"):format(lp.label or "?",
      (stood and lp.game and lp.before) and " Your earlier map pin is back." or ""))
  end
  return true
end
function Q.LastPin() return lastPin end

-- Puts a spot on the world map (the game's own map pin, followed on screen) and in TomTom if it is installed.
-- The same spot again takes the pin off (Q.Unpin). Returns true when a pin was put down.
function Q.Pin(map, x, y, label)
  local lp = lastPin
  local ours = pinStands()
  if lp and ours and lp.map == map and math.abs(lp.x - x) < 0.05 and math.abs(lp.y - y) < 0.05 then
    Q.Unpin()
    return false
  end
  -- what comes back when this pin is taken off: the map pin from before our pins (through several of ours in a row)
  local before, tracked
  if lp and ours and lp.game then
    before, tracked = lp.before, lp.tracked
  else
    before = userPin()
    tracked = before ~= nil and C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint
      and try(C_SuperTrack.IsSuperTrackingUserWaypoint) and true or false
  end
  local pinned, game, uid = false, false, nil
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint
      and (not C_Map.CanSetUserWaypointOnMap or try(C_Map.CanSetUserWaypointOnMap, map)) then
    game = pcall(function()
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
    pinned = game
  end
  if TomTom and TomTom.AddWaypoint then
    local ok, id = pcall(TomTom.AddWaypoint, TomTom, map, x / 100, y / 100, { title = label, from = "EverlookDB" })
    if ok then uid = id or true end
    pinned = ok or pinned
  end
  if pinned then
    lastPin = { map = map, x = x, y = y, label = label, game = game, uid = uid ~= true and uid or nil,
      before = game and before or nil, tracked = tracked }
  end
  -- standing on the spot already: say so instead of a pin under your feet that looks like nothing happened
  local here = C_Map and C_Map.GetBestMapForUnit and try(C_Map.GetBestMapForUnit, "player")
  local pos = here == map and C_Map.GetPlayerMapPosition and try(C_Map.GetPlayerMapPosition, map, "player")
  if pos and pos.x and math.abs(pos.x * 100 - x) < 2 and math.abs(pos.y * 100 - y) < 2 then
    ns.app:Print(("%s is right here (%.1f %.1f)."):format(label, x, y))
    return pinned
  end
  ns.app:Print(("%s%s, %s %.1f %.1f%s"):format(pinned and "on your map: " or "", label, Q.ZoneName(map), x, y,
    pinned and ". Click Map again to take it off." or ""))
  return pinned
end

-- The giver of quest q nearest to you, of those who talk to your side: { name, uiMapID, x, y }, or nil.
function Q.Giver(q, game) return ns.DungeonRoute and ns.DungeonRoute.giverFor(q, game) or nil end

-- Opens the game's quest log on a quest you have. Returns true when it could.
function Q.ShowInLog(id)
  local idx = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and try(C_QuestLog.GetLogIndexForQuestID, id)
  if not idx then return false end
  if QuestMapFrame_OpenToQuestDetails and pcall(QuestMapFrame_OpenToQuestDetails, id) then return true end
  if QuestLogFrame then
    if not QuestLogFrame:IsShown() and ShowUIPanel then pcall(ShowUIPanel, QuestLogFrame) end
    if QuestLog_SetSelection then pcall(QuestLog_SetSelection, idx) end
    if QuestLog_Update then pcall(QuestLog_Update) end
    return true
  end
  if ToggleQuestLog then pcall(ToggleQuestLog) return true end
  return false
end

-- Your progress on a quest in your log: its objectives' lines ("Lean Wolf Flank: 3/10").
function Q.Objectives(id)
  local out = {}
  local list = C_QuestLog and C_QuestLog.GetQuestObjectives and try(C_QuestLog.GetQuestObjectives, id)
  for _, o in ipairs(type(list) == "table" and list or {}) do
    if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
      out[#out + 1] = (o.finished and "|cff62cf88" or "") .. o.text .. (o.finished and "|r" or "")
    end
  end
  return out
end

function Q.Title(id, q)
  local t = C_QuestLog and C_QuestLog.GetTitleForQuestID and try(C_QuestLog.GetTitleForQuestID, id)
  if type(t) == "string" and t ~= "" then return t end
  return (q and q[4] ~= "" and q[4]) or ("quest " .. id)
end

-- The dungeon (its name in Dungeons.lua) a quest belongs to for your side, or nil: the quest itself or a step on the way
-- to one done inside.
local dungeonOf
function Q.DungeonOf(id)
  local D = data()
  if not (D and id) then return nil end
  if not dungeonOf then
    dungeonOf = {}
    local _, class = UnitClass("player")
    local me = { side = UnitFactionGroup("player") == "Horde" and 2 or 1, class = class }
    for _, d in ipairs(D.dungeons) do
      for _, chain in ipairs(d.chains) do
        if forYou(chain, me, D.quests) then
          for _, q in ipairs(chain) do dungeonOf[q] = dungeonOf[q] or d.name end
        end
      end
    end
  end
  return dungeonOf[id]
end
