-- EverlookDB: the quests for each dungeon, for the main window's Quests view (Loot.lua shows them). For a dungeon:
-- which of its quests are for you (your side and class), and what to do next for each: turn it in, finish it, or go
-- and pick up the next step of its chain from someone, with a Map button that pins that spot (and in TomTom, if you
-- have it). Data: Dungeons.lua (ns.DungeonData, written by Quarry's tools/dungeon_addon_data.py).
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

-- quests turned in this session: the game's done flag can lag a moment behind
local turnedIn = {}
local ev = CreateFrame("Frame")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:SetScript("OnEvent", function(_, _, id) if id then turnedIn[id] = true end end)

-- A fresh look at your quests and where you are.
function Q.ReadGame()
  local done = {}
  local QL = C_QuestLog or {}
  for _, id in ipairs(try(QL.GetAllCompletedQuestIDs) or {}) do done[id] = true end
  local _, class = UnitClass("player")
  local here
  local map = C_Map and try(C_Map.GetBestMapForUnit, "player")
  local pos = map and C_Map.GetPlayerMapPosition and try(C_Map.GetPlayerMapPosition, map, "player")
  if pos then
    local px, py
    if pos.GetXY then px, py = pos:GetXY() else px, py = pos.x, pos.y end
    if px then here = { map, px * 100, py * 100 } end
  end
  return {
    side = UnitFactionGroup("player") == "Horde" and 2 or 1,
    class = class,
    level = UnitLevel and UnitLevel("player") or 1,
    here = here,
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
    zoneNames[map] = info and info.name or ("map " .. map)
  end
  return zoneNames[map]
end

-- Where a map spot is in the world, to compare distances across zones; nil when the game can't say.
local function world(map, x, y)
  if not (map and x and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local cont, pos = try(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
  if not pos then return nil end
  local wx, wy
  if pos.GetXY then wx, wy = pos:GetXY() else wx, wy = pos.x, pos.y end
  return cont, wx, wy
end

-- Who to go to for quest q: of its givers who talk to your side, the nearest one ({ name, map, x, y }).
function Q.Giver(q, game)
  if not q.from then
    if q[6] then return { q[5], q[6], q[7], q[8] } end
    return nil
  end
  local best, bestD
  local hc, hx, hy
  if game.here then hc, hx, hy = world(game.here[1], game.here[2], game.here[3]) end
  for _, f in ipairs(q.from) do
    if f[5] == 0 or f[5] == game.side then
      local d = 1e9
      local c, x, y = world(f[2], f[3], f[4])
      if hc and c == hc then d = (x - hx) ^ 2 + (y - hy) ^ 2
      elseif game.here and f[2] == game.here[1] then d = (f[3] - game.here[2]) ^ 2 + (f[4] - game.here[3]) ^ 2 end
      if not bestD or d < bestD then best, bestD = { f[1], f[2], f[3], f[4] }, d end
    end
  end
  return best
end

-- Where the entrance is: the game knows which zone a world spot is in; the data's guess is the fallback.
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

-- Puts a spot on the world map (the game's own pin, followed on screen) and in TomTom if it is installed.
function Q.Pin(map, x, y, label)
  local pinned = false
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint
      and (not C_Map.CanSetUserWaypointOnMap or try(C_Map.CanSetUserWaypointOnMap, map)) then
    pinned = pcall(function()
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
  end
  if TomTom and TomTom.AddWaypoint then
    pinned = pcall(TomTom.AddWaypoint, TomTom, map, x / 100, y / 100, { title = label, from = "EverlookDB" }) or pinned
  end
  ns.app:Print(("%s%s, %s %.1f %.1f"):format(pinned and "on your map: " or "", label, Q.ZoneName(map), x, y))
  return pinned
end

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
