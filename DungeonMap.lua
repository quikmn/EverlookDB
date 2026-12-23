-- EverlookDB: dungeon maps. The game has no map of the inside of a dungeon, so we bring our own (the game's own minimap
-- textures, stitched by everlookdb.com: Media/Dungeon, DungeonMapData.lua). One view (M.NewView) is drawn in three places:
-- the Map tab of a dungeon's page (DungeonPage.lua), over the world map when you open it inside a dungeon, and in a small
-- window of its own (/edb map). Drag to pull it around, mouse wheel to zoom.
-- Pins: bosses (red, numbered in encounter order), entrances (green), and what your quest log sends you to in here
-- (yellow; grey for a turn-in): hover one for the quests and objectives. Floors or wings get a button each.
-- Moved here from EverlookDB Quests.
local ADDON, ns = ...
if not ns.DungeonMapData then return end
local UI = LibStub("EverlookUI-1")

local M = {}
ns.DungeonMap = M

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Dungeon\\"
local TILE = 256
local PIN = { boss = "Interface\\COMMON\\Indicator-Red", door = "Interface\\COMMON\\Indicator-Green",
  quest = "Interface\\COMMON\\Indicator-Yellow", turnin = "Interface\\COMMON\\Indicator-Gray" }
M.HINT = "Drag to move the map, mouse wheel to zoom. Yellow: your quests. Red: bosses. Green: ways in."

local function ok_(ok, ...) if ok then return ... end end
local function try(f, ...)
  if not f then return nil end
  return ok_(pcall(f, ...))
end

-- the instance Map ID you are in (GetInstanceInfo's 8th value), when we have a map of it
function M.currentMap()
  local _, kind, _, _, _, _, _, id = try(GetInstanceInfo)
  if (kind == "party" or kind == "raid") and id and ns.DungeonMapData[id] then return id end
end

-- where you stand, in world coordinates (x north, y west, z up), when the game says (it may not inside dungeons)
function M.playerPos()
  local a, b, c = try(UnitPosition, "player")
  if type(a) == "number" and type(b) == "number" then return a, b, c end
end

local function holds(im, x, y, z)
  return x >= im.minX and x <= im.maxX and y >= im.minY and y <= im.maxY
    and (z == nil or ((im.zMin == nil or z >= im.zMin) and (im.zMax == nil or z < im.zMax)))
end
-- the image a world point is on (its floor by z when z is known)
function M.imageFor(d, x, y, z)
  for i, im in ipairs(d.images) do if holds(im, x, y, z) then return i end end
  if z ~= nil then for i, im in ipairs(d.images) do if holds(im, x, y, nil) then return i end end end
end

local function lower(s) return type(s) == "string" and s:lower() or "" end

-- objectives of a quest in your log: { text, done, kind }
local function objectives(id)
  local out = {}
  for _, o in ipairs(try(C_QuestLog and C_QuestLog.GetQuestObjectives, id) or {}) do
    out[#out + 1] = { text = o.text, done = o.finished, kind = o.type }
  end
  return out
end

local function itemName(id)
  if not id or id == 0 then return nil end
  if C_Item and C_Item.GetItemNameByID then local n = try(C_Item.GetItemNameByID, id) if n then return n end end
  return (try(GetItemInfo, id))
end

-- the objective a target answers: an unfinished one naming the creature or the item; nil = all of them are finished
local function openObjective(objs, want)
  local any
  for _, o in ipairs(objs) do
    if not o.done then
      any = any or o
      if want and want ~= "" and lower(o.text):find(lower(want), 1, true) then return o end
    end
  end
  return any
end

-- pins for map `id` from your quest log: { key = { quest lines } }, and which keys are turn-ins only
function M.questPins(id)
  local d = ns.DungeonMapData[id]
  local pins = {}
  if not (d and C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return pins end
  local n = try(C_QuestLog.GetNumQuestLogEntries) or 0
  for i = 1, n do
    local info = try(C_QuestLog.GetInfo, i)
    local qid = info and not info.isHeader and info.questID
    local targets = qid and d.quests[qid]
    if targets then
      local done = try(C_QuestLog.IsComplete, qid) or try(C_QuestLog.ReadyForTurnIn, qid)
      local objs = objectives(qid)
      for _, t in ipairs(targets) do
        local key, role, item = t[1], t[2], t[3]
        local line
        if role == "t" then
          if done or #objs == 0 then line = { title = info.title, turnin = true } end
        elseif not done then
          local o = openObjective(objs, role == "l" and itemName(item) or d.names[key])
          if o then line = { title = info.title, text = o.text } end
        end
        if line and d.spots[key] then
          local p = pins[key] or { lines = {}, turnin = true }
          p.lines[#p.lines + 1] = line
          p.turnin = p.turnin and line.turnin or false
          pins[key] = p
        end
      end
    end
  end
  return pins
end

------------------------------------------------------------------------
-- The view
------------------------------------------------------------------------
local FLOOR_H = 26

local function pinFrame(v, i)
  local p = v.pins[i]
  if p then return p end
  p = CreateFrame("Frame", nil, v.canvas)
  p.tex = p:CreateTexture(nil, "ARTWORK")
  p.tex:SetAllPoints()
  p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.text:SetPoint("CENTER", 0, 0)
  p:EnableMouse(true)
  p:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for k, l in ipairs(self.tip or {}) do
      if k == 1 then GameTooltip:SetText(l, 1, 1, 1) else GameTooltip:AddLine(l, 1, 0.82, 0, true) end
    end
    GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- a drag that starts on a pin moves the map too
  p:SetScript("OnMouseDown", function(_, b) v.view:GetScript("OnMouseDown")(v.view, b) end)
  p:SetScript("OnMouseUp", function(_, b) v.view:GetScript("OnMouseUp")(v.view, b) end)
  v.pins[i] = p
  return p
end

-- Draws the picture and the pins of the view's map at its zoom and place.
local function layout(v)
  local st = v.state
  local d = st.map and ns.DungeonMapData[st.map]
  if not d then return end
  local im = d.images[st.img] or d.images[1]
  local vw, vh = v.view:GetWidth(), v.view:GetHeight()
  if not vw or vw <= 0 or vh <= 0 then return end
  local s = math.min(vw / im.w, vh / im.h) * st.zoom
  local cw, ch = im.w * s, im.h * s
  -- keep the picture on screen: at most half of the view empty on any side
  local mx, my = math.max(0, (cw - vw) / 2 + vw / 2), math.max(0, (ch - vh) / 2 + vh / 2)
  st.ox = math.max(-mx, math.min(mx, st.ox))
  st.oy = math.max(-my, math.min(my, st.oy))
  v.canvas:ClearAllPoints()
  v.canvas:SetPoint("TOPLEFT", v.view, "TOPLEFT", (vw - cw) / 2 + st.ox, -((vh - ch) / 2 + st.oy))
  v.canvas:SetSize(cw, ch)
  local n = 0
  for c = 0, im.cols - 1 do
    for r = 0, im.rows - 1 do
      n = n + 1
      local t = v.tiles[n]
      if not t then
        t = v.canvas:CreateTexture(nil, "BACKGROUND")
        v.tiles[n] = t
      end
      t:SetTexture(MEDIA .. im.tex .. "_" .. c .. "_" .. r)
      -- the last column and row are padded out to 256: show only the picture's part
      local pw, ph = math.min(TILE, im.w - c * TILE), math.min(TILE, im.h - r * TILE)
      t:SetTexCoord(0, pw / TILE, 0, ph / TILE)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", v.canvas, "TOPLEFT", c * TILE * s, -r * TILE * s)
      t:SetSize(pw * s, ph * s)
      t:Show()
    end
  end
  for i = n + 1, #v.tiles do v.tiles[i]:Hide() end

  local used = 0
  local function place(x, y, z, kind, label, tip)
    if M.imageFor(d, x, y, z) ~= st.img then return end
    used = used + 1
    local p = pinFrame(v, used)
    local size = kind == "you" and 20 or kind == "boss" and 18 or 14
    p:SetSize(size, size)
    p.tex:SetTexture(kind == "you" and "Interface\\Minimap\\MinimapArrow" or PIN[kind])
    p.tex:SetRotation(kind == "you" and (try(GetPlayerFacing) or 0) or 0)
    p.text:SetText(label or "")
    p.tip, p.kind = tip, kind
    p:SetFrameLevel(v.canvas:GetFrameLevel() + (kind == "you" and 30 or kind == "boss" and 20 or 10))
    p:ClearAllPoints()
    p:SetPoint("CENTER", v.canvas, "TOPLEFT", (im.maxY - y) / (im.maxY - im.minY) * cw, -(im.maxX - x) / (im.maxX - im.minX) * ch)
    p:Show()
  end
  for _, door in ipairs(d.doors) do place(door[1], door[2], door[3], "door", nil, { "Entrance" }) end
  for i, b in ipairs(d.bosses) do place(b[3], b[4], b[5], "boss", tostring(i), { b[2] }) end
  for key, q in pairs(v.quests or {}) do
    for _, s in ipairs(d.spots[key] or {}) do
      local tip = { d.names[key] or "?" }
      for _, l in ipairs(q.lines) do
        tip[#tip + 1] = l.turnin and ("Turn in: " .. (l.title or "")) or ((l.title or "") .. ": " .. (l.text or ""))
      end
      place(s[1], s[2], s[3], q.turnin and "turnin" or "quest", nil, tip)
    end
  end
  local x, y, z = M.playerPos()
  if x and M.currentMap() == st.map then place(x, y, z, "you", nil, { UnitName("player") }) end
  for i = used + 1, #v.pins do v.pins[i]:Hide() end
end

-- how many of your quest spots are on image i
local function questSpots(d, quests, i)
  local n = 0
  for key in pairs(quests or {}) do
    for _, s in ipairs(d.spots[key] or {}) do if M.imageFor(d, s[1], s[2], s[3]) == i then n = n + 1 end end
  end
  return n
end

-- The floor or wing buttons over the picture (none for a dungeon with one picture).
local function floors(v)
  local d = ns.DungeonMapData[v.state.map]
  for _, b in ipairs(v.floors) do b:Hide() end
  local many = d and #d.images > 1
  v.view:SetPoint("TOPLEFT", 0, many and -FLOOR_H or 0)
  if not many then return end
  local x = 0
  for i, im in ipairs(d.images) do
    local b = v.floors[i]
    if not b then
      b = UI.Button(v, "", function(self) v:SetFloor(self.i) end, 60)
      b:SetHeight(20)
      v.floors[i] = b
    end
    b.i = i
    local n = questSpots(d, v.quests, i)
    local name = (im.wing and ("Wing " .. im.wing) or "") .. ((im.wing and im.floor) and " " or "") .. (im.floor and ("Floor " .. im.floor) or "")
    b:SetText(name .. (n > 0 and (" |cffffd100" .. n .. "|r") or ""))
    b:SetWidth(math.ceil(b.label:GetStringWidth() or 40) + 20)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", v, "TOPLEFT", x, 0)
    x = x + b:GetWidth() + 4
    b.border:SetColor(unpack(i == v.state.img and v.eluiTheme.accent or v.eluiTheme.border))
    b.label:SetTextColor(unpack(i == v.state.img and v.eluiTheme.accent or v.eluiTheme.text))
    b:Show()
  end
end

-- A map in `parent`: v:SetMap(instance map ID, bosses' NPC IDs or nil), v:SetFloor(i), v:Refresh().
function M.NewView(parent, T)
  local v = CreateFrame("Frame", nil, parent)
  v.eluiTheme = T or ns.app.T or UI.Theme
  v.tiles, v.pins, v.floors = {}, {}, {}
  v.state = { map = nil, img = 1, zoom = 1, ox = 0, oy = 0 }
  local view = CreateFrame("Frame", nil, v)
  view:SetPoint("TOPLEFT", 0, 0)
  view:SetPoint("BOTTOMRIGHT", 0, 0)
  if view.SetClipsChildren then view:SetClipsChildren(true) end
  view:EnableMouse(true)
  view:EnableMouseWheel(true)
  v.view = view
  v.canvas = CreateFrame("Frame", nil, view)
  local bg = view:CreateTexture(nil, "BACKGROUND", nil, -8)
  bg:SetAllPoints()
  bg:SetColorTexture(0.063, 0.07, 0.094, 1)

  view:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    local x, y = GetCursorPosition()
    self.drag = { x, y, v.state.ox, v.state.oy }
  end)
  view:SetScript("OnMouseUp", function(self) self.drag = nil end)
  view:SetScript("OnHide", function(self) self.drag = nil end)
  view:SetScript("OnMouseWheel", function(self, delta)
    local st = v.state
    local old = st.zoom
    st.zoom = math.max(1, math.min(6, st.zoom * (delta > 0 and 1.25 or 0.8)))
    -- zoom about the cursor: the point under it stays put
    local s = self:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local vx = cx / s - self:GetLeft() - self:GetWidth() / 2
    local vy = self:GetTop() - cy / s - self:GetHeight() / 2
    local k = st.zoom / old
    st.ox, st.oy = vx - (vx - st.ox) * k, vy - (vy - st.oy) * k
    layout(v)
  end)
  local tick = 0
  view:SetScript("OnUpdate", function(self, el)
    if self.drag then
      -- the button let go outside the picture: the drag is over
      if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self.drag = nil return end
      local s = self:GetEffectiveScale()
      local x, y = GetCursorPosition()
      v.state.ox = self.drag[3] + (x - self.drag[1]) / s
      v.state.oy = self.drag[4] - (y - self.drag[2]) / s
      layout(v)
      return
    end
    tick = tick + el
    if tick > 0.25 then
      tick = 0
      if v.state.map and M.currentMap() == v.state.map and M.playerPos() then layout(v) end
    end
  end)
  view:SetScript("OnSizeChanged", function() layout(v) end)

  function v:Refresh()
    if not self.state.map then return end
    self.quests = M.questPins(self.state.map)
    floors(self)
    layout(self)
  end
  function v:SetFloor(i)
    local st = self.state
    st.img, st.zoom, st.ox, st.oy = i, 1, 0, 0
    floors(self)
    layout(self)
  end
  -- Another dungeon: the floor you're on, else the one with this wing's bosses, else the one with most of your quest
  -- spots. The same dungeon again: it stays as you left it.
  function v:SetMap(id, npcs)
    local d = ns.DungeonMapData[id]
    if not d then return false end
    local st = self.state
    local key = id .. ":" .. (npcs and table.concat(npcs, ",") or "")
    if self.key ~= key then
      self.key = key
      st.map, st.zoom, st.ox, st.oy = id, 1, 0, 0
      self.quests = M.questPins(id)
      local x, y, z = M.playerPos()
      local at = x and M.currentMap() == id and M.imageFor(d, x, y, z)
      if not at then
        local mine = {}
        for _, n in ipairs(npcs or {}) do mine[n] = true end
        local best = -1
        for i = 1, #d.images do
          local n = questSpots(d, self.quests, i)
          for _, b in ipairs(d.bosses) do if mine[b[1]] and M.imageFor(d, b[3], b[4], b[5]) == i then n = n + 100 end end
          if n > best then at, best = i, n end
        end
      end
      st.img = at or 1
    end
    self:Refresh()
    return true
  end
  return v
end

------------------------------------------------------------------------
-- In its own window (/edb map), or over the world map
------------------------------------------------------------------------
local frame
local attached = false
local function S()
  local s = EverlookDBSettings
  if type(s) ~= "table" then return {} end
  if type(s.map) ~= "table" then s.map = {} end
  return s.map
end

local function build()
  local size = S().size
  frame = CreateFrame("Frame", "EverlookDBDungeonMap", UIParent)
  frame.eluiTheme = ns.app.T or UI.Theme
  frame:SetSize(size and size[1] or 720, size and size[2] or 600)
  frame:SetFrameStrata("HIGH")
  frame:SetResizable(true)
  if frame.SetResizeBounds then frame:SetResizeBounds(360, 300) end
  local function savePlace(self)
    if attached then return end
    local p, _, rp, x, y = self:GetPoint()
    S().point = { p, rp, x, y }
  end
  -- over the world map it doesn't move: its place there is not where its own window goes
  UI.Movable(frame, { name = "EverlookDB: dungeon map", canMove = function() return not attached end, onMoved = savePlace })
  UI.WindowChrome(frame, frame.eluiTheme)
  UI.TitleBar(frame, { title = "Dungeon map", icon = "map", sub = M.HINT, tip = M.HINT })
  frame.map = M.NewView(frame, frame.eluiTheme)
  frame.map:SetPoint("TOPLEFT", 8, -((UI.TITLEBAR_H or 28) + 8))
  frame.map:SetPoint("BOTTOMRIGHT", -8, 8)

  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(frame:GetFrameLevel() + 60)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  UI.Sizable(frame, grip, { minW = 360, minH = 300, canMove = function() return not attached end,
    onSized = function(self)
      S().size = { self:GetWidth(), self:GetHeight() }
      savePlace(self)
    end })
  frame.grip = grip

  frame:SetScript("OnShow", function() frame.map:Refresh() end)
  frame:RegisterEvent("QUEST_LOG_UPDATE")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:SetScript("OnEvent", function(self, ev)
    if ev == "PLAYER_ENTERING_WORLD" and attached then self:Hide() return end
    if not self:IsShown() or self.redraw then return end
    self.redraw = true
    C_Timer.After(0.3, function() self.redraw = nil; if self:IsShown() then self.map:Refresh() end end)
  end)
  frame:Hide()
  UI.CloseOnEscape(frame)
end

local function place(over)
  attached = over
  frame:ClearAllPoints()
  if over then
    local host = WorldMapFrame.ScrollContainer or WorldMapFrame
    frame:SetParent(host)
    frame:SetAllPoints(host)
    frame:SetFrameStrata(host:GetFrameStrata())
    frame:SetFrameLevel(host:GetFrameLevel() + 200)
    frame.grip:Hide()
  else
    local size, pt = S().size, S().point
    frame:SetParent(UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetSize(size and size[1] or 720, size and size[2] or 600)
    if pt then frame:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else frame:SetPoint("CENTER") end
    frame.grip:Show()
  end
end

-- The map of instance `id` (nil: the dungeon you're in) in the small window, or over the world map. False when there is none.
function M.Open(id, over, npcs)
  id = id or M.currentMap()
  if not (id and ns.DungeonMapData[id]) then return false end
  if not frame then build() end
  place(over and WorldMapFrame ~= nil or false)
  frame.titleBar:SetTitle(ns.DungeonMapData[id].name)
  frame:Show()
  return frame.map:SetMap(id, npcs)
end
function M.Window() return frame end
function M.IsAttached() return attached end

-- A dungeon with a map by a loose name ("depths"), for the raids the Dungeons page doesn't list yet.
function M.Find(text)
  text = lower(text)
  if text == "" then return nil end
  local nick = ns.Loot and ns.Loot.NICK and ns.Loot.NICK[text]
  for id, d in pairs(ns.DungeonMapData) do
    local name = lower(d.name)
    if name:find(text, 1, true) or (nick and (name:find(nick, 1, true) or nick:find(name, 1, true))) then return id end
  end
end

-- /edb map [dungeon]: opens the window, or closes it when it already shows that map. Returns true when it opened.
function M.Command(text)
  text = UI.Util.Trim(text or "")
  local id
  if text ~= "" then id = M.Find(text) else id = M.currentMap() end
  if not id then
    ns.app:Print(text ~= "" and ("no dungeon map for \"" .. text .. "\".")
      or "you're not in a dungeon with a map. Name one, like /edb map deadmines.")
    return false
  end
  if frame and frame:IsShown() and not attached and frame.map.state.map == id then frame:Hide() return false end
  return M.Open(id)
end

-- EverlookDB Quests before v0.14.0 has the same map and puts it over the world map itself: then ours stays away there.
local function oldQuests()
  local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  if not (meta and loaded and try(loaded, "EverlookDBQuests")) then return false end
  local major, minor = tostring(try(meta, "EverlookDBQuests", "Version") or ""):match("(%d+)%.(%d+)")
  return major ~= nil and tonumber(major) == 0 and tonumber(minor) < 14
end

-- opening the world map inside a dungeon we have a map of shows ours over it
local hooked
function M.Hook()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", function()
    if S().auto == false or oldQuests() then return end
    local id = M.currentMap()
    if id then M.Open(id, true) end
  end)
  WorldMapFrame:HookScript("OnHide", function()
    if frame and attached then frame:Hide() end
  end)
end

ns.app:Setting({
  key = "dungeonmap", type = "bool", label = "Show the dungeon's map on your world map",
  desc = "Inside a dungeon the game has no map: ours opens in its place, with bosses, ways in and your quests.",
  keywords = { "map", "dungeon", "world map", "inside", "boss", "floor" },
  get = function() return S().auto ~= false end, set = function(on) S().auto = on and true or false end,
})

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  -- turned off in EverlookDB Quests, where this setting was before: it stays off
  local q = rawget(_G, "EverlookDBQuestsDB")
  if S().auto == nil and type(q) == "table" and q.dmapAuto == false then S().auto = false end
  M.Hook()
end)
