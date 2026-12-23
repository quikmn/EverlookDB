-- The way through a dungeon's quests (DungeonQuests.lua, DungeonRoute.lua): the order (chain order kept, zone by zone,
-- done steps ticked, side, class and level), the live tick-over and the whole Sunken Temple route for both sides and every
-- class; then pins and the map of the inside (DungeonMap.lua). Shares run.lua's helpers.
local R, D, M = ns.DungeonRoute, ns.DungeonQuests, ns.DungeonMap
local Q = ns.DungeonData.quests
local mine = {} -- made-up quests, taken out again at the end
do
  local real = Q
  Q = setmetatable({}, { __index = real, __newindex = function(_, id, q) mine[id] = true; real[id] = q end })
end

-- world positions from the zone rectangles (tests/zones.lua), as C_Map.GetWorldPosFromMapPos would give them
local function world(map, x, y)
  local z = MOCK_ZONES[map]
  if not z then return nil end
  return z[2], z[5] - y / 100 * (z[5] - z[3]), z[6] - x / 100 * (z[6] - z[4])
end

local function game(o)
  local done, log, ready = {}, {}, {}
  for _, id in ipairs(o.done or {}) do done[id] = true end
  for _, id in ipairs(o.log or {}) do log[id] = true end
  for _, id in ipairs(o.ready or {}) do ready[id] = true; log[id] = true end
  local g = {
    side = o.side or 1, faction = (o.side or 1) == 2 and "Horde" or "Alliance", class = o.class or "WARRIOR",
    className = o.class or "WARRIOR", level = o.level or 50, here = o.here, world = world, inside = o.inside,
    done = function(id) return done[id] or false end,
    inLog = function(id) return log[id] or false end,
    ready = function(id) return ready[id] or false end,
  }
  g.set = function(kind, id, on)
    if kind == "done" then done[id] = on; if on then log[id] = nil; ready[id] = nil end
    elseif kind == "log" then log[id] = on
    elseif kind == "ready" then ready[id] = on; log[id] = on or log[id] end
  end
  return g
end

local function index(list, kind, id)
  for i, s in ipairs(list) do
    if s.kind == kind and (id == nil or s.id == id) then return i, s end
  end
end

-- every step after the steps it needs
local function depsBefore(list)
  local at = {}
  for i, s in ipairs(list) do at[s] = i end
  for i, s in ipairs(list) do
    for _, dep in ipairs(s.deps) do
      if not dep.done and not s.done and (at[dep] or 0) > i then return false, s end
    end
  end
  return true
end


local dungeon
step("dungeon quests: what to do next per chain, for your side, class and level", function()
  Q[910001] = { 15, 12, 0, "Step One", "Giver A", 1436, 50.0, 50.0 }
  Q[910002] = { 18, 14, 0, "Final A", "Giver B" }
  Q[910003] = { 18, 14, 0, "Final B", "Giver B" }
  Q[910004] = { 18, 14, 2, "Horde Only", "Giver H" }
  Q[910005] = { 30, 28, 0, "Too High", "Giver C", 1436, 10.0, 10.0 }
  Q[910006] = { 18, 14, 0, "Doing It", "Giver D" }
  Q[910007] = { 18, 14, 0, "Done One", "Giver E" }
  local d = { name = "Test", min = 15, max = 25, chains = {
    { 910001, 910002 }, { 910001, 910003 }, { 910004 }, { 910005 }, { 910006 }, { 910007 } } }
  local todo, done, total = D.Plan(d, game({ level = 23, done = { 910007 }, log = { 910006 } }))
  local out = {}
  for _, t in ipairs(todo) do out[#out + 1] = t.id .. ":" .. t.state .. ":" .. #t.finals .. ":" .. t.step .. "/" .. t.steps end
  check(table.concat(out, " ") == "910006:log:0:1/1 910001:get:2:1/2 910005:later:0:1/1", "plan: " .. table.concat(out, " "))
  check(done == 1 and total == 5 and D.Open(todo) == 2, ("counts: %d of %d, %d open"):format(done, total, D.Open(todo)))
  -- a skipped lead-in: step 2 is done, so the next thing is step 3, not the lead-in the game no longer offers
  Q[920001] = { 39, 34, 0, "Lead-in", "Crowley" }; Q[920002] = { 40, 34, 0, "Two", "Anton" }
  Q[920003] = { 40, 34, 0, "Three", "Anton" }; Q[920004] = { 42, 34, 0, "Four", "Anton" }
  todo, done, total = D.Plan({ name = "T", min = 30, max = 40, chains = { { 920001, 920002, 920003, 920004 }, { 920001, 920002 } } },
    game({ level = 37, done = { 920002 } }))
  check(#todo == 1 and todo[1].id == 920003 and done == 1 and total == 2, "skipped lead-in: " .. tostring(todo[1] and todo[1].id))
  -- class quests: only your class's; a chain with a class step is for that class
  Q[930001] = { 47, 40, 0, "For Paladins", "Giver", class = "PALADIN" }
  Q[930002] = { 47, 40, 0, "For Warriors and Paladins", "Giver", class = "WARRIOR,PALADIN" }
  Q[930003] = { 47, 40, 0, "After a Mage Lead-in", "Giver" }; Q[930004] = { 45, 40, 0, "Mage Lead-in", "Giver", class = "MAGE" }
  todo, done, total = D.Plan({ name = "T", min = 40, max = 50, chains = { { 930001 }, { 930002 }, { 930004, 930003 } } }, game({ level = 45 }))
  check(#todo == 1 and todo[1].id == 930002 and total == 1, "class quests")
  -- the data: Zul'Farrak's quests, and what Gahz'rilla needs
  local zf = D.ForInstance("Zul'Farrak")
  check(zf and #zf.chains >= 9, "Zul'Farrak quests: " .. tostring(zf and #zf.chains))
  check((Q[2770].need or ""):find("Mallet of Zul'Farrak", 1, true), "Gahz'rilla's mallet")
end)

step("dungeon route: chain order kept, zone by zone, your side's givers, the dungeon last; steps tick over live", function()
Q[940001] = { 20, 18, 0, "Lead One", "Ann", 1429, 40.0, 60.0 }
Q[940002] = { 22, 18, 0, "Lead Two", "Ben", 1413, 50.0, 50.0, to = { "Cid", 1431, 70.0, 40.0 } }
Q[940003] = { 24, 20, 0, "Into the Hole", "Cid", 1431, 70.0, 40.0 }
Q[940004] = { 23, 20, 0, "Duskwood Errand", "Dee", 1431, 20.0, 70.0, spot = { 1431, 30.0, 30.0 } }
Q[940005] = { 24, 20, 0, "Close By", "Eve", 1431, 21.0, 71.0 }
Q[940006] = { 26, 20, 2, "For the Horde", "Grunt", 1431, 50.0, 50.0 }
Q[940007] = { 26, 20, 0, "Paladins Only", "Lord", 1429, 41.0, 61.0, class = "PALADIN" }
Q[940008] = { 30, 28, 0, "Too High", "Old", 1431, 60.0, 60.0 }
Q[940009] = { 25, 20, 0, "Two Givers", "", 1431, 0, 0,
  from = { { "Alliance Giver", 1429, 42.0, 62.0, 1 }, { "Horde Giver", 1413, 52.0, 52.0, 2 }, { "Far Giver", 1431, 90.0, 10.0, 0 } } }
Q[940010] = { 25, 20, 0, "Inside Item", "", inside = true, to = { "Altar" } }
Q[940011] = { 25, 20, 0, "Errand's End", "Dee", 1431, 20.0, 70.0 }
dungeon = { name = "Test Hole", min = 20, max = 30, door = { 1431, 75.0, 45.0 }, chains = {
  { 940001, 940002, 940003 }, { 940004, 940011 }, { 940005 }, { 940006 }, { 940007 }, { 940008 }, { 940009 }, { 940010 } } }

local g = game({ side = 1, class = "WARRIOR", level = 23, here = { "", 1431, 25.0, 65.0 }, done = { 940005 } })
local plan = R.plan(dungeon, g)
local list = plan.list

-- side and class: the Horde chain and the paladin chain are left out
check(not index(list, "pickup", 940006), "Alliance doesn't see a Horde quest")
check(not index(list, "pickup", 940007), "a warrior doesn't see a paladin quest")
-- done steps are ticked and listed first, not hidden
local i5, s5 = index(list, "pickup", 940005)
check(i5 == 1 and s5.done, "a done quest is ticked and at the top")
-- chain order: each step after the ones it needs, even when the later step is nearer
local ok, bad = depsBefore(list)
check(ok, "a step comes after the steps it needs: " .. (bad and (bad.kind .. " " .. bad.id) or ""))
check(index(list, "turnin", 940001) < index(list, "pickup", 940002), "Lead One is handed in before Lead Two is picked up")
-- zone by zone: from Duskwood, the Duskwood steps you can take first, then Elwynn, then the Barrens (another continent)
local iErr = index(list, "pickup", 940004)
local iObj = index(list, "objective", 940004)
local iLead = index(list, "pickup", 940001)
local iBarrens = index(list, "objective", 940002) or index(list, "turnin", 940002)
check(iErr < iLead and iObj < iLead, "the Duskwood errand before going to Elwynn")
check(iLead < iBarrens, "Elwynn (same continent) before the Barrens")
-- the Duskwood errand: pick up from Dee, then the objective spot, then back to Dee
local _, obj = index(list, "objective", 940004)
check(obj and obj.where and obj.where[3] == 30.0, "the objective is at its spot")
local _, tin = index(list, "turnin", 940004)
check(tin and tin.where and tin.where[1] == "Dee", "turned in to the giver when nobody else takes it")
-- a hand-in to someone else (Lead Two goes to Cid in Duskwood)
local _, t2 = index(list, "turnin", 940002)
check(t2 and t2.where and t2.where[1] == "Cid" and t2.where[2] == 1431, "Lead Two is turned in to Cid")
-- your side's giver, the nearest one: Alliance Giver (Elwynn) or Far Giver (Duskwood), never the Horde one
local _, two = index(list, "pickup", 940009)
check(two and two.where and two.where[1] ~= "Horde Giver", "never the other side's giver")
-- the dungeon: enter after every pick-up for it, the dungeon quests inside, a quest that starts inside
local iEnter = index(list, "enter")
check(iEnter and iEnter > index(list, "pickup", 940003) and iEnter > index(list, "pickup", 940009), "enter after the pick-ups")
local iIn, sIn = index(list, "inside", 940010)
check(iIn and iIn > iEnter and not sIn.pickup, "a quest that starts inside is done inside")
check(index(list, "inside", 940003) > iEnter, "the dungeon quest is done inside")
check(index(list, "after", 940003) > iEnter, "and handed in after the run")
-- level: Too High (level 28) waits, at the end, and says from which level
local iHigh, sHigh = index(list, "pickup", 940008)
check(sHigh and sHigh.needs == 28 and iHigh > index(list, "after", 940003), "a step above your level comes last")
local _, detail = R.describe(sHigh)
check(detail:find("^At level 28: ") ~= nil, "it says at level 28: " .. tostring(detail))
-- next: the first step you can take
local nxt = R.nextStep(list)
check(nxt and nxt.kind == "pickup" and nxt.id == 940004, "next is the nearest pick-up: " .. (nxt and (nxt.kind .. " " .. nxt.id) or "none"))

-- live: accepting, finishing and turning in tick the rows over in place; the next step moves on
local before = {}
for i, s in ipairs(list) do before[i] = s end
g.set("log", 940004, true)
local newly = R.refresh(plan, g)
check(#newly == 1 and newly[1].kind == "pickup" and newly[1].id == 940004, "accepting the errand ticks its pick-up")
nxt = R.nextStep(list)
check(nxt and nxt.kind == "objective" and nxt.id == 940004, "then the objective is next")
g.set("ready", 940004, true)
newly = R.refresh(plan, g)
check(#newly == 1 and newly[1].kind == "objective", "finishing it ticks the objective")
check(R.nextStep(list).kind == "turnin", "then the turn-in is next")
g.set("done", 940004, true)
newly = R.refresh(plan, g)
check(#newly == 1 and newly[1].kind == "turnin", "turning it in ticks the turn-in")
local same = true
for i, s in ipairs(list) do if before[i] ~= s then same = false end end
check(same, "the rows stay where they are")
newly = R.refresh(plan, g)
check(#newly == 0, "nothing ticks twice")
-- a later step done first (a skipped lead-in): the lead-in counts as done
g.set("log", 940002, true)
R.refresh(plan, g)
check(select(2, index(list, "turnin", 940001)).done, "a lead-in you passed counts as done")
check((R.whyText(select(2, index(list, "turnin", 940001))) or ""):find("Lead Two", 1, true), "its hover says which later quest ticked it")
check((R.whyText(select(2, index(list, "pickup", 940004))) or ""):find("done", 1, true), "a turned-in quest says the game has it done")
check(R.whyText(select(2, index(list, "pickup", 940003))) == nil, "a step not done has no reason")
-- turning in a quest you never had in the log ticks every step of it
g.set("done", 940009, true)
newly = R.refresh(plan, g)
check(#newly == 3, "pick-up, the dungeon part and the hand-in tick together: " .. #newly)
end)

step("dungeon route: the whole Sunken Temple way for both sides and every class", function()
local st = D.ForInstance("Sunken Temple")
local count = 0
for _, d in ipairs(ns.DungeonData.dungeons) do if d.name == "Sunken Temple" then count = count + 1 end end
check(count == 1, "Sunken Temple is listed once, not " .. count .. " times")

local CLASSES = {
  [1] = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DRUID" },
  [2] = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" },
}
local HOME = { [1] = { "", 1453, 60.0, 60.0 }, [2] = { "", 1454, 50.0, 60.0 } }   -- Stormwind, Orgrimmar

local function stPlan(side, class, over)
  over = over or {}
  over.side, over.class, over.level = side, class, over.level or 50
  over.here = over.here or HOME[side]
  local gm = game(over)
  return R.plan(st, gm), gm
end

local function ids(list, kind)
  local s = {}
  for _, x in ipairs(list) do if x.kind == kind then s[x.id] = x end end
  return s
end

for side = 1, 2 do
  for _, class in ipairs(CLASSES[side]) do
    local p = stPlan(side, class)
    local l = p.list
    local tag = (side == 1 and "Alliance " or "Horde ") .. class
    local okDeps, badS = depsBefore(l)
    check(okDeps, tag .. ": a step before one it needs: " .. (badS and (badS.kind .. " " .. badS.id) or ""))
    local picks = ids(l, "pickup")
    -- every giver is someone your side can talk to
    for id, s in pairs(picks) do
      local q = Q[id]
      if q.from and s.where then
        local okSide = false
        for _, f in ipairs(q.from) do
          if f[1] == s.where[1] and (f[5] == 0 or f[5] == side) then okSide = true end
        end
        check(okSide, tag .. ": " .. q[4] .. " from " .. tostring(s.where[1]) .. ", who won't talk to you")
      end
      check(q[3] == 0 or q[3] == side, tag .. ": the other side's quest " .. q[4])
      check(not q.class or q.class:find(class, 1, true), tag .. ": another class's quest " .. q[4])
    end
    check(index(l, "enter") ~= nil, tag .. ": goes into the temple")
    -- both sides: the Stone Circle line (Into the Depths, Secret of the Circle) through their own Sunken Temple quest
    check(index(l, "inside", 3446) and index(l, "inside", 3447), tag .. ": Into the Depths and Secret of the Circle")
    check(picks[side == 2 and 3380 or 3445] and not picks[side == 2 and 3445 or 3380], tag .. ": own side's The Sunken Temple")
    check(index(l, "objective", 3444), tag .. ": the Stone Circle is fetched from Ratchet")
    if side == 1 then
      local _, explore = index(l, "objective", 1448)
      check(explore and explore.where and explore.where[2] == 1435, tag .. ": In Search of The Temple sends you to the Swamp of Sorrows")
    else
      local _, pool = index(l, "objective", 1424)
      check(pool and pool.where and pool.where[2] == 1435, tag .. ": Pool of Tears is done in the Swamp of Sorrows")
    end
    check(index(l, "pickup", 3444) > index(l, "turnin", side == 2 and 3380 or 3445), tag .. ": The Stone Circle after The Sunken Temple")
    -- each side's own chain
    check(side == 2 and picks[1424] or side == 1 and picks[1448], tag .. ": the faction chain")
    check(side == 2 and picks[4145] or side == 1 and picks[4141], tag .. ": Muigin and Larion")
    -- the class quest, if the class has one, picked up from your side
    local CLASSQ = { HUNTER = 8151, ROGUE = 8233, MAGE = 8250, PRIEST = 8254, SHAMAN = 8410, PALADIN = 8415,
      WARLOCK = 8419, WARRIOR = 8417, DRUID = 9053 }
    local cq = CLASSQ[class]
    if cq and not (class == "WARLOCK" and side == 1) and not (class == "MAGE" and side == 1) then
      check(picks[cq] and picks[cq].where, tag .. ": the class quest " .. Q[cq][4] .. " and where to get it")
    end
    -- level 60 Eranikus waits
    local _, eran = index(l, "inside", 8733)
    check(not eran or eran.needs == 60, tag .. ": Eranikus, Tyrant of the Dream waits for level 60")
    check(not index(l, "pickup", 8713) and not index(l, "inside", 8713), tag .. ": no Lunar Festival elder")
  end
end

-- with some steps done: a Horde priest who has done Pool of Tears and The Atal'ai Exile, has The Sunken Temple ready
-- to hand in, and is in Tanaris
local p2, g2 = stPlan(2, "PRIEST", { done = { 1424, 1429 }, ready = { 3380 }, here = { "", 1446, 52.0, 45.0 } })
local l2 = p2.list
check(select(2, index(l2, "pickup", 1424)).done and select(2, index(l2, "turnin", 1429)).done, "done steps ticked")
check(select(2, index(l2, "pickup", 3380)).done and not select(2, index(l2, "turnin", 3380)).done, "in the log: picked up, not handed in")
local n2 = R.nextStep(l2)
check(n2 and n2.kind == "turnin" and n2.id == 3380, "next: hand The Sunken Temple to Marvon, you're in Tanaris: " .. (n2 and (n2.kind .. " " .. n2.id) or "none"))
-- then it is handed in: it ticks over and the next step is The Stone Circle, from the same goblin
g2.set("done", 3380, true)
local newly2 = R.refresh(p2, g2)
check(#newly2 == 1 and newly2[1].id == 3380, "handing it in ticks it over")
n2 = R.nextStep(l2)
check(n2 and n2.kind == "pickup" and n2.id == 3444, "then The Stone Circle is next: " .. (n2 and (n2.kind .. " " .. n2.id) or "none"))

-- an Alliance warrior at level 50 who has done the whole Brohann chain up to Rhapsody's Tale
local p3 = stPlan(1, "WARRIOR", { done = { 1448, 1449, 1450, 1451, 1452, 1469 } })
local n3 = R.nextStep(p3.list)
check(n3 and n3.kind == "pickup" and n3.id == 1475, "Alliance: Into The Temple of Atal'Hakkar is next in Stormwind: " .. (n3 and (n3.kind .. " " .. n3.id) or "none"))
-- a chain with several quests of one name ("The True Masters"): each says which part it is
Q[940101] = { 30, 20, 0, "Same Name", "Ann", 1429, 40.0, 60.0 }
Q[940102] = { 30, 20, 0, "Same Name", "Ben", 1431, 50.0, 50.0 }
Q[940103] = { 30, 20, 0, "Other", "Cid", 1431, 52.0, 52.0 }
local sameDungeon = { name = "Same Hole", min = 20, max = 30, door = { 1431, 75.0, 45.0 }, chains = { { 940101, 940102, 940103 } } }
local samePlan = R.plan(sameDungeon, game({ side = 1, level = 30, here = { "", 1431, 25.0, 65.0 } }))
local _, p1 = index(samePlan.list, "pickup", 940101)
local _, p2 = index(samePlan.list, "pickup", 940102)
local _, p3 = index(samePlan.list, "pickup", 940103)
check(R.describe(p1):find("Same Name (part 1 of 2)", 1, true), "the first of two same-named quests says part 1 of 2: " .. tostring(R.describe(p1)))
check(R.describe(p2):find("(part 2 of 2)", 1, true), "the second says part 2 of 2")
check(not R.describe(p3):find("part", 1, true), "a quest with its own name has no part")
end)

step("pins: the same Map button again takes the pin off, and the map pin you had before comes back", function()
  local way = { uiMapID = 1429, position = { x = 0.5, y = 0.5 } }   -- your own map pin
  local tracking, tom, said = true, {}, nil
  stub("UiMapPoint", { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end })
  stub("C_Map", setmetatable({ SetUserWaypoint = function(p) way = p; tracking = false end,
    ClearUserWaypoint = function() way = nil; tracking = false end, HasUserWaypoint = function() return way ~= nil end,
    GetUserWaypoint = function() return way end, CanSetUserWaypointOnMap = function() return true end }, { __index = C_Map }))
  stub("C_SuperTrack", { SetSuperTrackedUserWaypoint = function(on) tracking = on end, IsSuperTrackingUserWaypoint = function() return tracking end })
  stub("TomTom", { AddWaypoint = function(_, map, x, y) tom[#tom + 1] = { map, x, y }; return tom[#tom] end,
    RemoveWaypoint = function(_, uid) for i, w in ipairs(tom) do if w == uid then table.remove(tom, i) end end end })
  D.Unpin(true)
  check(D.Pin(1431, 10, 20, "Old Chest") == true and way.uiMapID == 1431 and #tom == 1, "on the map and in TomTom")
  check(D.Pin(1431, 10, 20, "Old Chest") == false, "the same spot again is not a second pin")
  check(way and way.uiMapID == 1429 and way.position.x == 0.5 and tracking == true, "your own map pin is back, followed as before")
  check(#tom == 0, "out of TomTom too")
  -- two pins of ours in a row, then off: still your own pin that comes back
  D.Pin(1431, 10, 20, "Old Chest")
  D.Pin(1431, 30, 40, "Deep Npc")
  D.Pin(1431, 30, 40, "Deep Npc")
  check(way and way.uiMapID == 1429, "your own pin back after two of ours")
  -- you put your own pin since: taking ours off leaves yours alone
  D.Pin(1431, 10, 20, "Old Chest")
  way = { uiMapID = 1436, position = { x = 0.1, y = 0.1 } }
  D.Unpin(true)
  check(way and way.uiMapID == 1436 and D.LastPin() == nil, "your newer pin is left alone")
  unstubAll()
end)

step("dungeon map: /edb map opens it, over the world map it stays put, on its own it moves and keeps its size", function()
  local UI = LibStub("EverlookUI-1")
  local id = M.Find("brd")
  check(id, "Blackrock Depths by its nickname")
  check(M.Find("no such place") == nil, "no match is nil")
  SlashCmdList.EVERLOOKDB("map brd")
  local w = M.Window()
  check(w and w:IsShown() and not M.IsAttached(), "/edb map brd")
  local function savedState() return EverlookDBSettings.map or {} end
  w.StartMoving = function() error("the game's mover must not be used") end
  w.StartSizing = function() error("the game's sizer must not be used") end
  stub("WorldMapFrame", CreateFrame("Frame"))
  WorldMapFrame.ScrollContainer = CreateFrame("Frame")
  WorldMapFrame.ScrollContainer.GetFrameLevel = function() return 1 end
  M.Open(id, true)
  check(M.IsAttached(), "over the world map")
  if w:GetScript("OnDragStart") then
    w:GetScript("OnDragStart")(w)
    check(not UI.IsMoving(), "over the world map a drag doesn't move it")
    w:GetScript("OnDragStop")(w)
  end
  M.Open(id, false)
  check(not M.IsAttached(), "in its own window again")
  -- every map in the data opens, each floor too
  local n = 0
  for map in pairs(ns.DungeonMapData) do M.Open(map, false); n = n + 1 end
  check(n >= 25, "maps: " .. n)
  w.StartMoving, w.StartSizing = nil, nil
  w:Hide()
  check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
  unstubAll()
end)

for id in pairs(mine) do Q[id] = nil end
