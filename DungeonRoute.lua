-- EverlookDB: a dungeon's quests as steps in the order to do them, for the Dungeons page: pick up from X, do the
-- objective, turn in to Y, what to do inside, and what to hand in after the run. Moved here from EverlookDB Quests, where
-- it was the Get ready window.
--
-- The order keeps the running down: from where you stand it does everything in the zone you are in, then goes to the
-- nearest zone that has a step you can take (distances from the game's world positions; another continent counts as
-- far), and never puts a step before the steps it needs. Steps above your level come last ("at level N").
local ADDON, ns = ...

local R = {}
ns.DungeonRoute = R
local DQ = ns.DungeonQuests
if not DQ then return end

-- Who you can pick a quest up from: every giver that talks to your side ({ name, uiMapID, x, y }).
local function giversFor(q, side)
  local out = {}
  if q.from then
    for _, g in ipairs(q.from) do
      if g[5] == 0 or g[5] == side then out[#out + 1] = { g[1], g[2], g[3], g[4] } end
    end
  elseif q[6] then
    out[1] = { q[5], q[6], q[7], q[8] }
  end
  return out
end

-- The giver of quest q nearest to where you are, of those who talk to your side; nil when none is known.
function R.giverFor(q, game)
  local best, bestD
  for _, o in ipairs(giversFor(q, game.side)) do
    local d = R.distance(game, game.here, o)
    if not bestD or d < bestD then best, bestD = o, d end
  end
  return best
end

-- Steps: { kind, id, q, deps = { steps }, options = { places } | place, needs = level } with kind:
--   "pickup"    pick the quest up (from the nearest giver for your side)
--   "objective" do it where its objective is (when that place is known)
--   "turnin"    hand it in (or finish it and hand it in, when where to do it isn't known)
--   "enter"     go into the dungeon
--   "inside"    the dungeon quest itself, done inside
--   "after"     hand a dungeon quest in after the run
function R.build(d, game)
  local Q = ns.DungeonData.quests
  local nodes, order = {}, {}
  for _, chain in ipairs(d.chains) do
    if DQ.forYou(chain, game, Q) then
      for k, id in ipairs(chain) do
        local n = nodes[id]
        if not n then
          n = { id = id, q = Q[id] or {}, prev = {}, chains = {} }
          nodes[id] = n
          order[#order + 1] = n
        end
        n.chains[#n.chains + 1] = chain
        if k > 1 and not n.prev[chain[k - 1]] then
          n.prev[chain[k - 1]] = true
          n.prevList = n.prevList or {}
          n.prevList[#n.prevList + 1] = chain[k - 1]
        end
        if k < #chain then n.lead = true else n.final = true end
      end
    end
  end
  -- chain order first: lower level, then the quest id
  table.sort(order, function(a, b)
    if (a.q[2] or 0) ~= (b.q[2] or 0) then return (a.q[2] or 0) < (b.q[2] or 0) end
    return a.id < b.id
  end)

  local steps = {}
  local function add(s)
    s.deps = s.deps or {}
    steps[#steps + 1] = s
    return s
  end
  local enter = { kind = "enter", d = d, deps = {} }
  local last = {}   -- each quest's step that finishes it (its turn-in), for the next quest's pick-up
  local insideSteps = {}
  for _, n in ipairs(order) do
    local q = n.q
    -- a dungeon quest (the last step of a chain and no lead-in to another): its work is inside
    n.inside = n.final and not n.lead
    local options = giversFor(q, game.side)
    local pick
    if not (n.inside and #options == 0) then
      pick = add({ kind = "pickup", id = n.id, q = q, options = options })
      n.pick = pick
    end
    if n.inside then
      local s = add({ kind = "inside", id = n.id, q = q, deps = { enter }, pickup = pick })
      if pick then enter.deps[#enter.deps + 1] = pick end
      insideSteps[#insideSteps + 1] = s
      if not q.inside then
        local to = q.to and q.to[2] and { q.to[1], q.to[2], q.to[3], q.to[4] }
        add({ kind = "after", id = n.id, q = q, place = to, sameAs = not to and pick or nil, deps = { s } })
      end
      last[n.id] = s
    else
      local before = pick
      if q.spot then
        before = add({ kind = "objective", id = n.id, q = q, place = { "", q.spot[1], q.spot[2], q.spot[3] }, deps = { pick } })
      end
      local to = q.to and q.to[2] and { q.to[1], q.to[2], q.to[3], q.to[4] }
      local kind = q.inside and "inside" or "turnin"
      local t = add({ kind = kind, id = n.id, q = q, place = to, sameAs = not to and pick or nil, deps = { before },
        merged = not q.spot })
      if kind == "inside" then t.deps[#t.deps + 1] = enter; insideSteps[#insideSteps + 1] = t end
      last[n.id] = t
    end
  end
  -- a pick-up waits for the quests before it to be handed in (wired once every quest has its steps: a twin from
  -- the other side's chain can sort after the quest it leads to)
  for _, n in ipairs(order) do
    for _, p in ipairs(n.pick and n.prevList or {}) do
      if last[p] then n.pick.deps[#n.pick.deps + 1] = last[p] end
    end
  end
  if #insideSteps > 0 then
    add(enter)
    enter.insideSteps = insideSteps
  end
  for _, s in ipairs(steps) do s.nodes = nodes end
  return steps, nodes
end

-- How far apart two places are (in yards on one continent; another continent counts as far). Unknown: by zone.
local FAR = 1e6
local function distance(game, a, b)
  if not a or not b then return FAR / 2 end
  local w = game.world
  if w then
    local ca, ax, ay = w(a[2], a[3], a[4])
    local cb, bx, by = w(b[2], b[3], b[4])
    if ca and cb then
      if ca ~= cb then return FAR + math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) / 1000 end
      return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
    end
  end
  if a[2] == b[2] then return math.sqrt((a[3] - b[3]) ^ 2 + (a[4] - b[4]) ^ 2) end
  return FAR / 4
end
R.distance = distance

-- The chain a quest is in has a later step you've done or have in your log: the game no longer offers this one
-- (lead-ins like "Brother Anton" that many players skip), so it counts as done.
local function passed(n, game)
  for _, chain in ipairs(n.chains) do
    local seen = false
    for _, id in ipairs(chain) do
      if seen and (game.done(id) or game.inLog(id)) then return id end
      if id == n.id then seen = true end
    end
  end
  return nil
end

-- Why a step is ticked, in words (nil when it isn't): what the game told us
function R.whyText(s)
  if not (s and s.done and s.why) then return nil end
  local w = s.why
  if w == "done" then return "Ticked: the game says you have done this quest (#" .. tostring(s.id) .. ")." end
  if w == "log" then return "Ticked: this quest is in your quest log (#" .. tostring(s.id) .. ")." end
  if w == "ready" then return "Ticked: its objectives are complete." end
  local later = tonumber(w:match("^later:(%d+)"))
  if later then
    local q = ns.DungeonData and ns.DungeonData.quests and ns.DungeonData.quests[later]
    local name = q and q[4] or ("#" .. later)
    return "Ticked: you have done or hold " .. name .. " (#" .. later .. "), which comes later in this chain."
  end
  return nil
end

-- Ticks each step done or not from the game, and which wait for a level (needs = the level). Returns the steps that
-- went from not done to done since the last call.
function R.status(steps, game)
  local nodes = steps[1] and steps[1].nodes or {}
  local qdone, inLog, ready, why = {}, {}, {}, {}
  for id, n in pairs(nodes) do
    local later = not game.done(id) and passed(n, game)
    qdone[id] = game.done(id) or later
    why[id] = game.done(id) and "done" or later and ("later:" .. later) or nil
    inLog[id] = not qdone[id] and game.inLog(id)
    ready[id] = inLog[id] and game.ready(id)
  end
  local newly = {}
  for _, s in ipairs(steps) do
    local was = s.done
    local id = s.id
    if s.kind == "pickup" then s.done = qdone[id] or inLog[id]
    elseif s.kind == "objective" then s.done = qdone[id] or ready[id]
    elseif s.kind == "inside" then s.done = qdone[id] or (ready[id] and not s.q.inside)
    elseif s.kind == "turnin" or s.kind == "after" then s.done = qdone[id]
    end
    s.done = s.done and true or false
    s.inLog, s.ready = inLog[id], ready[id]
    -- why it is ticked, for the hover: the game says done, it is in your log, or a later quest of its chain is
    s.why = s.done and (why[id] or (inLog[id] and "log") or (ready[id] and "ready")) or nil
  end
  -- the dungeon: done when everything inside is, or while you are in it
  for _, s in ipairs(steps) do
    if s.kind == "enter" then
      local all = true
      for _, i in ipairs(s.insideSteps or {}) do if not i.done then all = false end end
      local here = game.inside and s.d.name and (game.inside == s.d.name or s.d.name:find((game.inside:gsub("^The ", "")), 1, true) == 1)
      s.done = all or here and true or false
    end
  end
  -- level: a step waits for its quest's minimum level, or for a step it needs that waits
  for _, s in ipairs(steps) do s.needs = nil end
  for _ = 1, 10 do   -- again until nothing changes: a step can come before one it needs in the list
    local changed = false
    for _, s in ipairs(steps) do
      local need = 0
      if not s.done and s.kind ~= "enter" then
        local min = s.q and s.q[2] or 0
        if min > game.level then need = min end
        for _, dep in ipairs(s.deps) do
          if dep.needs and dep.needs > need then need = dep.needs end
        end
      end
      need = need > 0 and need or nil
      if need ~= s.needs then s.needs, changed = need, true end
    end
    if not changed then break end
  end
  for _, s in ipairs(steps) do
    if s.done and s.wasPending then newly[#newly + 1] = s end
    s.wasPending = not s.done
  end
  return newly
end

-- Where a step is: its place, the giver nearest to `from` (pick-ups), the pick-up's giver (turn-ins with no other
-- taker), the entrance (enter); nil inside the dungeon or when not known.
local function placeOf(s, game, from)
  if s.kind == "pickup" then
    if s.chosen then return s.chosen end
    local best, bestD
    for _, o in ipairs(s.options) do
      local dd = distance(game, from, o)
      if not bestD or dd < bestD then best, bestD = o, dd end
    end
    return best
  elseif s.kind == "enter" then
    local map, x, y = DQ.Entrance(s.d)
    if map then return { s.d.name, map, x, y } end
  elseif s.kind == "inside" then
    return nil
  elseif s.place then
    return s.place
  elseif s.sameAs then
    return s.sameAs.chosen or placeOf(s.sameAs, game, from)
  end
end
R.placeOf = placeOf

-- The running a stretch of steps takes: from `from`, place to place, and on to `to` (the entrance) if given.
local function cost(seq, game, from, to)
  local total, pos = 0, from
  for _, s in ipairs(seq) do
    local p = s.where
    if p and p[2] then
      if pos then total = total + distance(game, pos, p) end
      pos = p
    end
  end
  if to and pos then total = total + distance(game, pos, to) end
  return total
end

-- Every step after the steps it needs (those placed before the stretch count as there).
local function valid(seq, before)
  local seen = {}
  for _, s in ipairs(seq) do
    for _, dep in ipairs(s.deps) do
      if not dep.done and not before[dep] and not seen[dep] then return false end
    end
    seen[s] = true
  end
  return true
end

-- The nearest-first order can leave a detour (the Hinterlands, back to Stonard, over to Tanaris, then back to the
-- Sunken Temple in the swamp). This moves whole zone visits to another place in the stretch while that is shorter
-- and every step still comes after what it needs.
local function improve(seq, game, from, to, before)
  for _ = 1, 40 do
    local groups = {}
    for _, s in ipairs(seq) do
      local m = s.where and s.where[2]
      local g = groups[#groups]
      if g and (m == nil or m == g.map) then g[#g + 1] = s
      else groups[#groups + 1] = { map = m, s } end
    end
    if #groups < 3 then return seq end
    local best, bestCost = nil, cost(seq, game, from, to) - 1
    for gi = 1, #groups do
      for ti = 1, #groups do
        if ti ~= gi then
          local order = {}
          for k, g in ipairs(groups) do if k ~= gi then order[#order + 1] = g end end
          table.insert(order, ti, groups[gi])
          local cand = {}
          for _, g in ipairs(order) do for _, s in ipairs(g) do cand[#cand + 1] = s end end
          if valid(cand, before) then
            local c = cost(cand, game, from, to)
            if c < bestCost then best, bestCost = cand, c end
          end
        end
      end
    end
    if not best then return seq end
    seq = best
  end
  return seq
end
R.cost = cost

-- Puts the steps in the order to do them (see the top of the file). Done steps come first, ticked, in chain order.
function R.order(steps, game)
  R.status(steps, game)
  local out, placed = {}, {}
  for _, s in ipairs(steps) do
    if s.done then
      s.where = placeOf(s, game, game.here)
      out[#out + 1] = s
      placed[s] = true
    end
  end
  local function ready(s)
    for _, dep in ipairs(s.deps) do if not placed[dep] then return false end end
    return true
  end
  local pos = game.here
  local function route(pool, score)
    while true do
      local best, bestKey, bestPlace
      for _, s in ipairs(pool) do
        if not placed[s] and ready(s) then
          local p = placeOf(s, game, pos)
          local k1, k2 = score(s, p)
          if not bestKey or k1 < bestKey[1] or (k1 == bestKey[1] and k2 < bestKey[2]) then
            best, bestKey, bestPlace = s, { k1, k2 }, p
          end
        end
      end
      if not best then return end
      placed[best] = true
      if best.kind == "pickup" then best.chosen = bestPlace end
      best.where = bestPlace
      out[#out + 1] = best
      if bestPlace then pos = bestPlace end
    end
  end
  -- 1: what you can do now before the dungeon, zone by zone
  local now, inside, after, later = {}, {}, {}, {}
  for _, s in ipairs(steps) do
    if not s.done then
      if s.needs then later[#later + 1] = s
      elseif s.kind == "inside" or s.kind == "enter" then inside[#inside + 1] = s
      elseif s.kind == "after" then after[#after + 1] = s
      else now[#now + 1] = s end
    end
  end
  local function nearest(s, p)
    if not p then return 2, 0 end                      -- where it is isn't known: after the places that are
    if pos and p[2] == pos[2] then return 0, distance(game, pos, p) end   -- the zone you're in first
    return 1, distance(game, pos, p)
  end
  local start, from = #out + 1, pos
  route(now, nearest)
  -- then shorten it, ending at the entrance
  local seg, before = {}, {}
  for k = 1, start - 1 do before[out[k]] = true end
  for k = start, #out do seg[#seg + 1] = out[k] end
  local door
  for _, s in ipairs(inside) do if s.kind == "enter" then door = placeOf(s, game, pos) end end
  seg = improve(seg, game, from, door, before)
  for k, s in ipairs(seg) do out[start + k - 1] = s end
  pos = seg[#seg] and seg[#seg].where or pos
  for k = #seg, 1, -1 do
    if seg[k].where and seg[k].where[2] then pos = seg[k].where break end
  end
  -- 2: the dungeon (when every step it needs is placed: steps that wait for a level don't hold it back)
  for _, s in ipairs(inside) do
    if s.kind == "enter" then
      for k = #s.deps, 1, -1 do
        if s.deps[k].needs then table.remove(s.deps, k) end
      end
    end
  end
  route(inside, function(s) return s.kind == "enter" and 0 or 1, (s.q and s.q[1] or 0) end)
  -- 3: hand-ins after the run, from the entrance; 4: what waits for a level, lowest level first
  route(after, nearest)
  route(later, function(s, p)
    local a, b = nearest(s, p)
    return s.needs * 10 + a, b
  end)
  -- anything left (a loop in the data): at the end, so nothing is lost
  for _, s in ipairs(steps) do
    if not placed[s] then out[#out + 1] = s; placed[s] = true end
  end
  return out
end

-- The first step you can take now: not done, not waiting for a level, everything it needs done.
function R.nextStep(list)
  for _, s in ipairs(list) do
    if not s.done and not s.needs then
      local ok = true
      for _, dep in ipairs(s.deps) do if not dep.done then ok = false; break end end
      if ok then return s end
    end
  end
end

-- A whole route for dungeon d: { d, list (in order), steps }.
function R.plan(d, game)
  local steps = R.build(d, game)
  local list = R.order(steps, game)
  return { d = d, list = list, steps = steps }
end

-- Updates a plan from the game without changing its order. Returns the steps that have just been done.
function R.refresh(plan, game)
  return R.status(plan.steps, game)
end

---------------------------------------------------------------------------------------------------------------------
-- The words for a step

local function at(p)
  if not p or not p[2] then return "" end
  return ("%s %.1f, %.1f"):format(DQ.ZoneName(p[2]), p[3], p[4])
end

-- A quest's title; when its chain has several of that name (six "The True Masters"), which one: "(part 2 of 6)"
local function questTitle(s)
  local t = DQ.Title(s.id, s.q)
  local n = s.nodes and s.nodes[s.id]
  local Q = ns.DungeonData and ns.DungeonData.quests
  if not (n and n.chains and Q and s.q) then return t end
  for _, chain in ipairs(n.chains) do
    local same, at = {}, nil
    for _, id in ipairs(chain) do
      if Q[id] and Q[id][4] == s.q[4] then
        same[#same + 1] = id
        if id == s.id then at = #same end
      end
    end
    if at and #same > 1 then return ("%s (part %d of %d)"):format(t, at, #same) end
  end
  return t
end
R.questTitle = questTitle

-- What to do (one line) and the details (who, where, what for).
function R.describe(s)
  local t = s.kind ~= "enter" and questTitle(s)
  local p = s.where
  local what, detail
  if s.kind == "pickup" then
    what = "Pick up " .. t
    detail = p and (("from %s, %s"):format(p[1] ~= "" and p[1] or "?", at(p))) or "where it starts isn't known yet"
  elseif s.kind == "objective" then
    what = "Do " .. t
    detail = (s.q.goal and (s.q.goal .. " ") or "") .. at(p)
  elseif s.kind == "turnin" then
    local to = p and (("to %s, %s"):format(p[1] ~= "" and p[1] or "?", at(p))) or "to whoever gave it to you"
    if s.merged and not s.ready and not s.done then
      what = "Finish " .. t .. " and turn it in"
      detail = (s.q.goal and (s.q.goal .. " ") or "") .. "Then " .. to:gsub("^to", "turn it in to")
    else
      what = "Turn in " .. t
      detail = to
    end
  elseif s.kind == "enter" then
    what = "Go into " .. s.d.name
    detail = p and ("Entrance: " .. at(p)) or "the entrance"
  elseif s.kind == "inside" then
    what = "In the dungeon: " .. t
    if not s.pickup and not s.q.to then
      detail = "Starts inside (from something you find there). "
    elseif not s.pickup then
      detail = "Starts inside. "
    else
      detail = ""
    end
    detail = detail .. (s.q.goal or "")
    if s.q.need then detail = detail .. " " .. s.q.need end
  elseif s.kind == "after" then
    what = "Turn in " .. t
    detail = (p and (("to %s, %s"):format(p[1] ~= "" and p[1] or "?", at(p))) or "to whoever gave it to you") .. " (after the dungeon)"
  end
  if s.needs and not s.done then detail = ("At level %d: %s"):format(s.needs, detail) end
  return what, detail
end
