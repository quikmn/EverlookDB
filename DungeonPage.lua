-- EverlookDB: the Dungeons page of the main window (/edb). One page per dungeon or raid: on the left a search and the list
-- (the ones for your level first), on the right the dungeon with its tabs:
--   Quests  what to do for its quests, step by step: before you go, in the dungeon, after the run (DungeonRoute.lua), with
--           the chosen quest's goal, rewards and chain beside it
--   Loot    what each boss, the trash and the quests give, and what the Undermine Reals it pays buy, with the filters
--           (Loot.lua)
--   Map     the inside of the dungeon (DungeonMap.lua)
-- The list on the left also opens the Undermine Real vendor page (everything sold for the dungeon currency).
-- The search on the left finds a dungeon (sfk, 30, raid); words that aren't a dungeon show matching loot from all of them.
-- Saved: the dungeon, tab, boss and filters you were on (EverlookDBSettings.loot).
local ADDON, ns = ...
local UI = LibStub("EverlookUI-1")
local U = UI.Util
local app, Loot, Main, D = ns.app, ns.Loot, ns.Main, ns.LootData
if not (app and Loot and Main and D) then return end
local DQ, Route, DMap = ns.DungeonQuests, ns.DungeonRoute, ns.DungeonMap

local T = app.T or UI.MakeTheme({ 1.0, 0.824, 0.0 })
local LEFT_W, BOSS_W, DETAIL_W, HERO_H = 216, 180, 240, 78
local ITEM_H, FOUND_H, STEP_H = 36, 50, 46
local BLUE, GREEN, GOLD = { 0.48, 0.70, 1 }, { 0.38, 0.81, 0.53 }, { 1, 0.82, 0 }
local win

local function rgba(c) return c[1], c[2], c[3], c[4] or 1 end

local function S()
  local s = EverlookDBSettings
  if type(s) ~= "table" then return {} end
  if type(s.loot) ~= "table" then s.loot = {} end
  s = s.loot
  if s.boss == "quests" then s.boss, s.tab = 0, "quests" end -- as v0.18.0 and before kept it
  return s
end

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

local function levels(inst)
  if not (inst.min and inst.min > 0) then return "" end
  return inst.min == inst.max and tostring(inst.min) or (inst.min .. "-" .. inst.max)
end

-- names too long for the list (the whole name is in its tooltip and on the page)
local function shortName(inst)
  return (inst.name:gsub("^Scarlet Monastery %- ", "Monastery: "):gsub(" Gate%)$", ")"):gsub("^Excavation Site: ", "Excavation: "))
end

local function findInstance(id)
  for _, inst in ipairs(D.instances) do if inst.id == id then return inst end end
end

local function forYourLevel(inst)
  local lv = UnitLevel("player") or 0
  return inst.kind ~= "r" and inst.min > 0 and lv >= inst.min and lv <= inst.max
end

-- the dungeon shown: the one you chose, else the first one for your level
local function chosen()
  local s = S()
  local inst = findInstance(s.instance)
  if inst then return inst end
  for _, i in ipairs(D.instances) do if forYourLevel(i) then inst = i break end end
  inst = inst or D.instances[1]
  s.instance, s.boss = inst.id, 0
  return inst
end

------------------------------------------------------------------------
-- A list of rows on a scroll page; rows are reused
------------------------------------------------------------------------
local function List(parent)
  local scroll = UI.ScrollPage(parent)
  local l = { scroll = scroll, child = scroll.child, rows = {}, used = 0, y = 0 }
  function l:Begin() self.used = 0; self.y = 0 end
  function l:Row(h, gap)
    self.used = self.used + 1
    local r = self.rows[self.used]
    if not r then
      r = CreateFrame("Button", nil, self.child)
      r.card = U.Round(r, 4, "BACKGROUND")
      r.card:SetAllPoints(r)
      r.card:SetVertexColor(rgba(T.surface))
      r.hl = U.Round(r, 4, "BACKGROUND", 1)
      r.hl:SetAllPoints(r)
      r.bar = U.Solid(r, "ARTWORK", rgba(T.accent))
      r.bar:SetWidth(2)
      r.bar:SetPoint("TOPLEFT", 0, -6)
      r.bar:SetPoint("BOTTOMLEFT", 0, 6)
      for _, k in ipairs({ "text", "sub", "where", "right", "num" }) do
        r[k] = UI.Text(r, k == "text" and T.font or T.fontSmall, k == "text" and T.text or T.muted)
        r[k]:SetWordWrap(false)
      end
      r.right:SetJustifyH("RIGHT")
      r.num:SetJustifyH("CENTER")
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.have = r:CreateTexture(nil, "OVERLAY")
      r.have:SetSize(12, 12)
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
    self.y = self.y + h + (gap or 0)
    r.onEnter, r.onClick, r.selected, r.isLootRow, r.steps, r.item = nil, nil, false, nil, nil, nil
    r.card:Hide(); r.hl:Hide(); r.bar:Hide(); r.icon:Hide(); r.have:Hide()
    if r.map then r.map:Hide() end
    if r.button then r.button:Hide() end
    for _, k in ipairs({ "text", "sub", "where", "right", "num" }) do
      local f = r[k]
      f:ClearAllPoints()
      f:SetText("")
      f:SetWidth(0)
      f:SetWordWrap(false)
      f:SetTextColor(rgba(k == "text" and T.text or T.muted))
      f:SetAlpha(1)
    end
    r.num:SetJustifyH("CENTER")
    U.SetFont(r.text, T.font)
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
    r.text:SetPoint("BOTTOMLEFT", 8, 5)
    r.text:SetText(text)
    r.text:SetTextColor(rgba(T.gold))
    return r
  end
  -- a wrapped line of text as wide as w; its height follows the text
  function l:Text(text, w, color, small)
    local r = self:Row(20)
    r:EnableMouse(false)
    local size = small and T.fontSmall or T.font
    U.SetFont(r.text, size)
    r.text:SetPoint("TOPLEFT", 8, -3)
    r.text:SetWordWrap(true)
    r.text:SetJustifyH("LEFT")
    r.text:SetWidth(w)
    r.text:SetText(text)
    r.text:SetTextColor(rgba(color or T.muted))
    local h = tonumber(r.text:GetStringHeight()) or 0
    if h < size then -- not measured yet: about two characters to a font size
      h = 0
      for para in (text .. "\n"):gmatch("(.-)\n") do h = h + math.max(1, math.ceil(#para * size * 0.5 / w)) * (size + 3) end
    end
    h = math.ceil(h) + 7
    r:SetHeight(h)
    self.y = self.y + h - 20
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

local function listIn(p)
  local l = List(p)
  l.scroll:SetPoint("TOPLEFT", 4, -4)
  l.scroll:SetPoint("BOTTOMRIGHT", -18, 4)
  return l
end

-- the Map button of a row: the spot on your world map; the same one again takes it off
local function mapButton(r, p, label)
  if not r.map then
    r.map = UI.Button(r, "Map", function(self) DQ.Pin(self.spot[2], self.spot[3], self.spot[4], self.what) end, 46)
    r.map:SetHeight(20)
    UI.Tooltip(r.map, "Map", "Puts the spot on your world map (and in TomTom, if you have it). Once more takes it off.")
  end
  r.map.spot, r.map.what = p, (p[1] and p[1] ~= "") and p[1] or label
  r.map:ClearAllPoints()
  r.map:SetPoint("RIGHT", -8, 0)
  r.map:Show()
  return r.map
end

local refresh, refreshBody, refreshList, openDungeon

------------------------------------------------------------------------
-- Items
------------------------------------------------------------------------
local function itemTooltip(row, r, inst, boss)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
  if not ok or GameTooltip:NumLines() == 0 then
    local it = Loot.Item(r.id)
    GameTooltip:AddLine(it and it.name or ("Item " .. r.id), qualityColor(it and it.q or 1))
  end
  GameTooltip:AddLine(" ")
  local where = r.quest and ("Quest: " .. Loot.QuestName(r.quest)) or boss or "Trash mobs"
  if r.npc and inst.names and inst.names[r.npc] then where = where .. " (likeliest from " .. inst.names[r.npc] .. ")" end
  GameTooltip:AddDoubleLine(where .. ", " .. inst.name, Loot.ChanceText(r), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddLine(Loot.ChanceNote(r), 0.6, 0.62, 0.68, true)
  if Loot.Have(r.id) then GameTooltip:AddLine("You have this one.", 0.38, 0.81, 0.53) end
  GameTooltip:AddLine("Shift-click: link in chat.  Ctrl-click: try it on.", 0.6, 0.62, 0.68)
  GameTooltip:Show()
end

-- One item. e = { row, inst, boss, quest }; found: a search result, with a third line that says where it's from.
local function itemRow(L, e, found, onClick)
  local r, inst = e.row, e.inst
  local it = Loot.Item(r.id)
  if not it then return end
  local row = L:Row(found and FOUND_H or ITEM_H)
  row.isLootRow, row.item = true, r -- its tooltip says where the item drops itself
  row.icon:ClearAllPoints()
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 8, 0)
  row.icon:SetTexture(itemIcon(r.id))
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.icon:SetVertexColor(1, 1, 1)
  row.icon:Show()
  row.right:SetPoint("RIGHT", -10, 0)
  row.right:SetWidth(74)
  row.right:SetText(Loot.ChanceText(r))
  row.right:SetTextColor(rgba(r.src == "e" and T.muted or r.src == "q" and T.gold or T.text))
  row.text:SetPoint("TOPLEFT", 42, -4)
  row.text:SetPoint("RIGHT", row.right, "LEFT", -24, 0)
  row.text:SetText(it.name)
  row.text:SetTextColor(qualityColor(it.q))
  row.sub:SetPoint("TOPLEFT", 42, -19)
  row.sub:SetPoint("RIGHT", row.right, "LEFT", -24, 0)
  local sub = Loot.Describe(it)
  if r.quest and not found then sub = (sub ~= "" and (sub .. "  \194\183  ") or "") .. Loot.QuestName(r.quest) end
  row.sub:SetText(sub)
  if found then
    row.where:SetPoint("BOTTOMLEFT", 42, 5)
    row.where:SetPoint("RIGHT", -10, 0)
    row.where:SetText(Loot.Where(e))
  end
  if Loot.Have(r.id) then
    if UI.SetIcon(row.have, "check") then row.have:SetVertexColor(rgba(T.ok)) end
    row.have:ClearAllPoints()
    row.have:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
  end
  row.onEnter = function(self) itemTooltip(self, r, inst, e.boss) end
  row.onClick = function() if not Loot.Click(r.id) and onClick then onClick() end end
  return row
end

------------------------------------------------------------------------
-- The Quests tab
------------------------------------------------------------------------
local plan -- the shown dungeon's: { id, d, route, game, done, total, open }
local showDone = false

-- fresh: a new order from where you stand; otherwise the order stays as you saw it and only what's done changes
local function questPlan(inst, fresh)
  local d = DQ and Route and Route.plan and DQ.ForInstance(inst.name)
  if not d then plan = nil return nil end
  local game = DQ.ReadGame()
  if fresh or not plan or plan.id ~= inst.id then
    plan = { id = inst.id, d = d, route = Route.plan(d, game) }
  else
    Route.refresh(plan.route, game)
  end
  local todo, done, total = DQ.Plan(d, game)
  plan.game, plan.done, plan.total, plan.open = game, done, total, DQ.Open(todo)
  return plan
end

local GROUPS = { { "before", "Before you go" }, { "inside", "In the dungeon" }, { "after", "After the run" }, { "later", "At a higher level" } }

-- does it need something you still have to do inside?
local function pastInside(s, seen)
  if seen[s] ~= nil then return seen[s] end
  seen[s] = false
  for _, dep in ipairs(s.deps) do
    if not dep.done and (dep.kind == "inside" or pastInside(dep, seen)) then seen[s] = true break end
  end
  return seen[s]
end

local function groupOf(s, seen)
  if s.needs then return "later" end
  if s.kind == "inside" then return "inside" end
  if s.kind == "after" or pastInside(s, seen) then return "after" end
  return "before"
end

-- what a step asks of you: "pickup", "finish" (do it, somewhere outside), "turnin" or "inside"
local function actOf(s)
  if s.kind == "pickup" or s.kind == "inside" then return s.kind end
  if s.kind == "objective" or (s.kind == "turnin" and s.merged and not s.ready) then return "finish" end
  return "turnin"
end

local function samePlace(a, b)
  return a and b and a[2] and a[2] == b[2] and a[1] == b[1] and math.abs(a[3] - b[3]) < 0.3 and math.abs(a[4] - b[4]) < 0.3
end

-- the steps a step still waits for (the way in aside); a quest done inside waits for picking it up
local function waits(s)
  local out = {}
  for _, dep in ipairs(s.deps) do if not dep.done and dep.kind ~= "enter" then out[#out + 1] = dep end end
  if s.kind == "inside" and s.pickup and not s.pickup.done then out[#out + 1] = s.pickup end
  return out
end
local function open(s) return #waits(s) == 0 end

-- Is it on the list? What you can do now, and what one of those opens for the dungeon. The rest of a long chain waits:
-- its first open step says how far it is ("step 2 of 10 to ..."), and the chain is in the pane on the right.
local function near(s)
  local w = waits(s)
  if #w == 0 then return true end
  local n = s.nodes and s.nodes[s.id]
  local through = s.kind == "inside" or s.kind == "after"
  if not through and not (s.kind == "pickup" and n and n.inside) then return false end
  for _, dep in ipairs(w) do if not (through and near(dep) or open(dep)) then return false end end
  return true
end

-- how many quests come before a quest that you haven't done, by its shortest chain
local function questsFirst(s, game)
  local n = s.nodes and s.nodes[s.id]
  local least
  for _, chain in ipairs(n and n.chains or {}) do
    local c = 0
    for _, id in ipairs(chain) do
      if id == s.id then break end
      if game.done(id) then c = 0 else c = c + 1 end
    end
    if not least or c < least then least = c end
  end
  return least or 0
end

-- The route as rows: { steps, group, act, n = its number, first = quests to do before it }, and the steps already done.
-- Picking up or turning in several quests at the same person is one row.
local function stepRows(p)
  local rows, done, seen = {}, {}, {}
  local byGroup = { before = {}, inside = {}, after = {}, later = {} }
  for _, s in ipairs(p.route.list) do
    if s.done then
      if s.kind ~= "enter" then done[#done + 1] = s end
    elseif s.kind == "inside" and not s.needs and not near(s) then
      byGroup.inside[#byGroup.inside + 1] = { steps = { s }, group = "inside", act = "inside", first = questsFirst(s, p.game) }
    elseif s.kind ~= "enter" and near(s) then
      local g = groupOf(s, seen)
      local act = actOf(s)
      local l = byGroup[g]
      local last = l[#l]
      if last and last.act == act and (act == "pickup" or act == "turnin") and samePlace(last.steps[1].where, s.where)
        and (last.steps[1].ready and true or false) == (s.ready and true or false) and last.steps[1].needs == s.needs then
        last.steps[#last.steps + 1] = s
      else
        l[#l + 1] = { steps = { s }, group = g, act = act }
      end
    end
  end
  local numOf = {}
  for _, g in ipairs(GROUPS) do
    for _, row in ipairs(byGroup[g[1]]) do
      rows[#rows + 1] = row
      row.n = #rows
      for _, s in ipairs(row.steps) do numOf[s] = row.n end
    end
  end
  for _, row in ipairs(rows) do
    row.wait = 0
    for _, s in ipairs(row.steps) do
      for _, dep in ipairs(waits(s)) do
        if numOf[dep] and numOf[dep] ~= row.n then row.wait = math.max(row.wait, numOf[dep]) end
      end
    end
  end
  return rows, done
end

local function lvl(q) return (q and (q[1] or 0) > 0) and (" |cff8d94a3[%d]|r"):format(q[1]) or "" end

local function names(steps)
  local out = {}
  for i, s in ipairs(steps) do
    if i == 4 and #steps > 4 then out[#out + 1] = ("%d more"):format(#steps - 3) break end
    out[#out + 1] = DQ.Title(s.id, s.q) .. lvl(s.q)
  end
  if #out == 1 then return out[1] end
  return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end

local function placeText(p)
  if not p then return nil end
  local at = p[2] and ("%s %.1f, %.1f"):format(DQ.ZoneName(p[2]), p[3], p[4]) or ""
  if p[1] and p[1] ~= "" then return at ~= "" and (p[1] .. ", " .. at) or p[1] end
  return at ~= "" and at or nil
end

-- the quest a lead-in is for (its chain's last), which step of the chain it is, and of how many
local function leadsTo(s)
  local n = s.nodes and s.nodes[s.id]
  for _, chain in ipairs(n and n.chains or {}) do
    if chain[#chain] ~= s.id then
      for k, id in ipairs(chain) do if id == s.id then return chain[#chain], k, #chain end end
    end
  end
end

local VERB = { pickup = "Pick up: ", finish = "Finish: ", turnin = "Turn in: ", inside = "" }

local function rowWords(row)
  local s = row.steps[1]
  local title = VERB[row.act] .. names(row.steps)
  local sub
  if row.act == "pickup" then sub = placeText(s.where) or "Where it starts isn't known yet"
  elseif row.act == "turnin" then sub = placeText(s.where) or "To whoever gave it to you"
  else
    local o = s.inLog and DQ.Objectives(s.id) or {}
    sub = #o > 0 and table.concat(o, ", ") or s.q.goal or placeText(s.where) or ""
  end
  if row.group ~= "inside" and #row.steps == 1 then
    local final, k, n = leadsTo(s)
    if final then sub = ("%s  \194\183  step %d of %d to %s"):format(sub, k, n, Loot.QuestName(final)) end
  end
  -- the tag at the right end: what it is waiting for, or what to do now
  local tag, color
  if s.needs then tag, color = "level " .. s.needs, T.muted
  elseif row.first then tag, color = row.first .. (row.first == 1 and " quest first" or " quests first"), T.muted
  elseif row.wait > 0 and row.act ~= "turnin" then tag, color = "after step " .. row.wait, T.muted
  elseif row.act == "pickup" then tag, color = "Pick up", GOLD
  elseif s.ready then tag, color = "Turn in", GREEN
  elseif s.inLog then tag, color = "In your log", BLUE
  elseif row.act == "inside" and not s.pickup then tag, color = "Starts inside", T.muted
  elseif row.wait > 0 and row.group ~= "after" then tag, color = "after step " .. row.wait, T.muted end
  return title, sub, tag, color
end

local function rowKey(row) return row.act .. ":" .. row.steps[1].id end

local function drawSteps()
  local L = win.steps
  L:Begin()
  if not plan then L:End() return end
  local rows, done = stepRows(plan)
  local pick
  for _, row in ipairs(rows) do if rowKey(row) == win.step then pick = row end end
  if not pick then
    -- nothing chosen (or it's done): the first one you can do now
    local nextStep = Route.nextStep(plan.route.list)
    if nextStep and nextStep.kind == "enter" then nextStep = nil end
    for _, row in ipairs(rows) do
      for _, s in ipairs(row.steps) do if s == nextStep then pick = row end end
    end
    pick = pick or rows[1]
    win.step = pick and rowKey(pick)
  end
  if #rows == 0 then
    L:Text(plan.total > 0 and "You've done every quest here." or "No quests here for your side and class.", 340)
  end
  local group
  for _, row in ipairs(rows) do
    if row.group ~= group then
      group = row.group
      for _, g in ipairs(GROUPS) do if g[1] == group then L:Heading(g[2]) end end
    end
    local s = row.steps[1]
    local title, sub, tag, color = rowWords(row)
    local r = L:Row(STEP_H, 4)
    r.steps = row
    r.card:Show()
    if row == pick then L:Select(r) end
    r.num:SetPoint("LEFT", 6, 0)
    r.num:SetWidth(22)
    r.num:SetText(row.n)
    local spot = s.where and s.where[2] and row.act ~= "inside" and s.where
    if spot then mapButton(r, spot, DQ.Title(s.id, s.q)) end
    r.right:SetPoint("TOPRIGHT", spot and -62 or -10, -9)
    r.right:SetText(tag or "")
    r.right:SetTextColor(rgba(color or T.muted))
    r.text:SetPoint("TOPLEFT", 32, -8)
    r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.text:SetText(title)
    r.sub:SetPoint("TOPLEFT", 32, -26)
    r.sub:SetPoint("RIGHT", spot and -62 or -10, 0)
    r.sub:SetText(sub)
    r.onClick = function() win.step = rowKey(row); refreshBody() end
    r.onEnter = function(self)
      if not ((self.text.IsTruncated and self.text:IsTruncated()) or (self.sub.IsTruncated and self.sub:IsTruncated())) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(title, 1, 1, 1, true)
      GameTooltip:AddLine(sub, 0.6, 0.62, 0.68, true)
      GameTooltip:Show()
    end
  end
  if #done > 0 then
    local r = L:Row(26)
    r.text:SetPoint("LEFT", 8, 0)
    r.text:SetText(("%s (%d)"):format(showDone and "Hide what's done" or "Show what's done", #done))
    r.text:SetTextColor(rgba(T.muted))
    r.onClick = function() showDone = not showDone; refreshBody() end
    if showDone then
      for _, s in ipairs(done) do
        local d = L:Row(22)
        if UI.SetIcon(d.have, "check") then d.have:SetVertexColor(rgba(T.ok)) end
        d.have:ClearAllPoints()
        d.have:SetPoint("LEFT", 11, 0)
        d.text:SetPoint("LEFT", 32, 0)
        d.text:SetPoint("RIGHT", -8, 0)
        d.text:SetText((VERB[actOf(s)]) .. names({ s }))
        d.text:SetTextColor(rgba(T.muted))
        local why = Route.whyText and Route.whyText(s)
        if why then
          d.onEnter = function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(why, 0.6, 0.62, 0.68, true)
            GameTooltip:Show()
          end
        end
      end
    end
  end
  L:End()
  return pick
end

-- One quest in the pane on the right: goal, progress, what it gives, who starts and ends it, its chain.
local function drawQuest(L, s, inst, w)
  local q, game = s.q or {}, plan.game
  local head = L:Text(DQ.Title(s.id, q) .. lvl(q), w, T.gold)
  U.SetFont(head.text, T.font + 1)
  if q.goal then L:Text(q.goal, w, T.text) end
  local o = s.inLog and DQ.Objectives(s.id) or {}
  if #o > 0 then L:Text(table.concat(o, "\n"), w, T.text, true) end
  if q.need then L:Text((q.needHow and q.needHow ~= "") and q.needHow or q.need, w, T.muted, true) end
  -- rewards
  local gives, picks = {}, {}
  for _, r in ipairs(Loot.Rewards(inst)) do
    if r.quest == s.id then local l = r.pick and picks or gives; l[#l + 1] = r end
  end
  for _, part in ipairs({ { "Pick one", picks }, { "You get", gives } }) do
    if #part[2] > 0 then
      L:Heading(part[1])
      for _, r in ipairs(part[2]) do
        local row = itemRow(L, { row = r, inst = inst, quest = r.quest })
        if row then
          row.right:SetText("")
          row.right:SetWidth(1)
          row.sub:SetText(Loot.Describe(Loot.Item(r.id)))
        end
      end
    end
  end
  -- who
  local from = DQ.Giver(q, game)
  local lines = {}
  if from and placeText(from) then lines[#lines + 1] = "|cffe6e8eeStarts|r  " .. placeText(from) end
  if q.to and placeText(q.to) then lines[#lines + 1] = "|cffe6e8eeTurn in|r  " .. placeText(q.to) end
  if #lines > 0 then L:Text(table.concat(lines, "\n"), w, T.muted, true) end
  -- its chain, with where you are
  local n = s.nodes and s.nodes[s.id]
  local chain
  for _, c in ipairs(n and n.chains or {}) do if #c > 1 and (not chain or #c > #chain) then chain = c end end
  if chain then
    L:Heading("The chain")
    local steps = {}
    for k, id in ipairs(chain) do
      local name = Loot.QuestName(id)
      if game.done(id) then name = "|cff62cf88" .. name .. "|r"
      elseif id == s.id then name = "|cffffd200" .. name .. "|r" end
      steps[#steps + 1] = k .. ". " .. name
    end
    L:Text(table.concat(steps, "\n"), w, T.muted, true)
  end
  if s.inLog then
    local r = L:Row(32)
    r:EnableMouse(false)
    if not r.button then
      r.button = UI.Button(r, "Open in quest log", function(self)
        if not DQ.ShowInLog(self.id) then app:Print("open your quest log to see it.") end
      end, 150)
      r.button:SetHeight(22)
      r.button:SetPoint("TOPLEFT", 8, -6)
    end
    r.button.id = s.id
    r.button:Show()
  end
end

local function drawDetail(pick, inst)
  local L = win.detail
  L:Begin()
  if pick then
    for i, s in ipairs(pick.steps) do
      if i > 1 then L:Row(12):EnableMouse(false) end
      drawQuest(L, s, inst, DETAIL_W - 40)
    end
  end
  L:End()
  local key = pick and (inst.id .. ":" .. rowKey(pick))
  if win.detailKey ~= key then win.detailKey = key; L:Top() end
end

------------------------------------------------------------------------
-- The Loot tab, and loot found by the search on the left
------------------------------------------------------------------------
local function filters() local s = S(); return { mine = s.mine, slot = s.slot or "any", armor = s.armor or "any" } end
local function filtered() local s = S(); return s.mine or (s.slot or "any") ~= "any" or (s.armor or "any") ~= "any" end

-- bosses your quests here need: named in the goal of a quest you haven't done, or the one its item drops from
-- (Sneed's Shredder: Sneed)
local function questBosses(inst)
  local out = {}
  if not plan then return out end
  local md = DMap and ns.DungeonMapData[inst.map]
  for _, s in ipairs(plan.route.list) do
    if s.kind == "inside" and not s.done and s.q then
      local words = { Loot.Lower(s.q.goal) }
      for _, t in ipairs(md and md.quests[s.id] or {}) do
        if t[2] ~= "t" and md.names[t[1]] then words[#words + 1] = Loot.Lower(md.names[t[1]]) end
      end
      for i, b in ipairs(inst.bosses) do
        for _, w in ipairs(words) do
          if not out[i] and w:find(Loot.Lower(b[1]), 1, true) then out[i] = s end
        end
      end
    end
  end
  return out
end

local function drawBosses(inst)
  local L, s = win.bosses, S()
  L:Begin()
  local needed = questBosses(inst)
  local function add(label, idx, n, quest)
    local r = L:Row(26)
    r.text:SetPoint("LEFT", 10, 0)
    r.text:SetPoint("RIGHT", -34, 0)
    r.text:SetText(label .. (quest and "  |cffffd100!|r" or ""))
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetText(n > 0 and n or "")
    -- a search shows the whole dungeon's matches: "All loot" is the one chosen while it is on
    local searching = U.Trim(win.within:GetText() or "") ~= ""
    if (searching and 0 or s.boss or 0) == idx then L:Select(r) end
    r.onEnter = function(self)
      if not quest and not (self.text.IsTruncated and self.text:IsTruncated()) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      if quest then GameTooltip:AddLine("For your quest " .. DQ.Title(quest.id, quest.q), 1, 0.82, 0, true) end
      GameTooltip:Show()
    end
    r.onClick = function()
      S().boss = idx
      if win.within:GetText() ~= "" then win.within:SetText("") end -- picking a boss ends the search
      refreshBody(); win.items:Top()
    end
  end
  local trash, gifts = #Loot.BossRows(inst), #Loot.Rewards(inst)
  local all = trash + gifts
  for _, b in ipairs(inst.bosses) do all = all + #Loot.BossRows(inst, b) end
  add("All loot", 0, all)
  for i, b in ipairs(inst.bosses) do add(b[1], i, #Loot.BossRows(inst, b), needed[i]) end
  if trash > 0 then add("Trash mobs", -1, trash) end
  if gifts > 0 then add("Quest rewards", "rewards", gifts) end
  if Loot.RealsFor(inst) and #Loot.RealRows() > 0 then
    add("Undermine Reals", "reals", #Loot.RealRows())
    local r = L.rows[L.used]
    r.onEnter = function(self)
      local text, all = Loot.RealsRunText(inst)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Undermine Reals", 1, 1, 1)
      GameTooltip:AddLine(("This dungeon pays %s%s. What they buy: %d items."):format(text, all and "" or " (the rest not verified)", #Loot.RealRows()), 1, 0.82, 0, true)
      GameTooltip:Show()
    end
  end
  L:End()
end

-- What's shown: { title, entries }, one per boss (all loot), or the one chosen.
local function lootGroups(inst, which)
  local groups = {}
  local function add(title, rows, boss)
    local l = {}
    for _, r in ipairs(rows) do l[#l + 1] = { row = r, inst = inst, boss = boss, quest = r.quest } end
    groups[#groups + 1] = { title, l }
  end
  for i, b in ipairs(inst.bosses) do if which == 0 or which == i then add(b[1], Loot.BossRows(inst, b), b[1]) end end
  if which == 0 or which == -1 then add("Trash mobs", Loot.BossRows(inst)) end
  if which == 0 or which == "rewards" then add("Quest rewards", Loot.Rewards(inst)) end
  return groups
end

-- opens the quest a reward is from: its step on the Quests tab
local function openQuest(id)
  S().tab = "quests"
  win.step = nil
  if plan then
    for _, row in ipairs(stepRows(plan)) do
      for _, s in ipairs(row.steps) do if s.id == id and not win.step then win.step = rowKey(row) end end
    end
  end
  refresh()
end

local drawReals
local function drawLoot(inst)
  if S().boss == "reals" then
    if Loot.RealsFor(inst) then return drawReals(inst) end
    S().boss = 0
  end
  local L, s, f = win.items, S(), filters()
  local text = U.Trim(win.within:GetText() or "")
  local hits
  if text ~= "" then
    hits = {}
    for _, e in ipairs((Loot.Search(text, f, 5000))) do
      if e.inst == inst then hits[e.row.id .. ":" .. (e.quest or e.boss or "")] = true end
    end
  end
  -- a search looks through the whole dungeon, not only the boss on the left; a boss whose name has the words shows
  -- all its loot ("gloom": Old Gloomlurker)
  local groups = lootGroups(inst, hits and 0 or s.boss or 0)
  if #groups == 0 then s.boss = 0; groups = lootGroups(inst, 0) end
  local named = {}
  if hits then
    local w = Loot.Lower(text)
    for _, b in ipairs(inst.bosses) do if Loot.Lower(b[1]):find(w, 1, true) then named[b[1]] = true end end
  end
  L:Begin()
  local shown, total = 0, 0
  for _, g in ipairs(groups) do
    local rows = {}
    for _, e in ipairs(g[2]) do
      total = total + 1
      local it = Loot.Item(e.row.id)
      if it and Loot.Passes(it, f) and (not hits or named[e.boss or ""] or hits[e.row.id .. ":" .. (e.quest or e.boss or "")]) then rows[#rows + 1] = e end
    end
    if #rows > 0 then L:Heading(g[1]) end
    for _, e in ipairs(rows) do itemRow(L, e, false, e.quest and function() openQuest(e.quest) end or nil) end
    shown = shown + #rows
  end
  if total == 0 then L:Text("No loot list here yet. What players loot here fills it in.", 380)
  elseif shown == 0 then L:Text("Nothing here matches.", 380) end
  L:End()
  win.say:SetText(total == 0 and "" or shown == total and (shown .. " items") or (shown .. " of " .. total .. " items"))
end

local function drawFound(text)
  local L = win.found
  local hits, more = Loot.Search(text, filters(), 200)
  win.foundTitle:SetText("Loot in every dungeon: " .. text)
  win.foundCount:SetText(#hits == 0 and "" or ((more and "more than " or "") .. #hits .. " items"))
  L:Begin()
  for _, e in ipairs(hits) do
    itemRow(L, e, true, function()
      local boss = e.quest and "rewards" or -1
      for i, b in ipairs(e.inst.bosses) do if b[1] == e.boss then boss = i end end
      openDungeon(e.inst, "loot", boss)
    end)
  end
  if #hits == 0 then
    L:Text("Nothing matches." .. (filtered() and " The filters above may hide it." or "")
      .. " You can search by name, stat (agility, spell power), kind (staff, mail, ring, 2h, recipe), dungeon (sfk, brd) and level (<25).", 580)
  end
  L:End()
end

------------------------------------------------------------------------
-- Tarnished Undermine Real: what it buys, in a dungeon's Loot tab (the entry under the bosses) and on the Undermine Real
-- vendor page. How many Reals a dungeon pays is a player guide's rule that our players haven't confirmed: it always
-- says so.
------------------------------------------------------------------------
local REALS_W, RUNS_W = 64, 84

local function realIcon(size)
  local R = Loot.Reals()
  return ("|T%d:%d:%d:0:0|t"):format(R and R.icon or 133799, size or 14, size or 14)
end

local function goldText(c)
  local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
  return (g > 0 and (g .. "g ") or "") .. s .. "s"
end

-- "Booty Bay, Stranglethorn Vale 28.5, 75.8"
local function vendorPlace(v)
  local zone = DQ and DQ.ZoneName(v.map) or ("map " .. v.map)
  return ("%s%s %.1f, %.1f"):format(v.sub ~= "" and (v.sub .. ", ") or "", zone, v.x, v.y)
end

-- the cost column: "[icon] 100", "~100" when nobody has seen this item's price yet
local function realCost(r) return (r.src == "e" and "~" or "") .. r.n .. " " .. realIcon(14) end

local function priceNote(r)
  if r.src == "c" then return "Price as players saw it at the vendor." end
  if r.src == "g" then return "Price as EG Link's players saw it at the vendor." end
  return "Nobody has seen this item's price yet (the vendor shows each class its own). The same kind of item costs this much."
end

-- What sorts first: gear for your class (use 1: it can wear it and the stats are its own), then other goods (2: not gear),
-- then gear for other classes (0); the cheapest first in each
local ORDER = { [1] = 1, [2] = 2, [0] = 3 }
local function byUse(rows)
  local out = {}
  for _, r in ipairs(rows) do out[#out + 1] = r end
  local use = {}
  for _, r in ipairs(out) do
    local it = Loot.Item(r.id)
    use[r] = it.inv == 0 and 2 or (Loot.Usable(it) and Loot.Fits(it)) and 1 or 0
  end
  table.sort(out, function(a, b)
    if use[a] ~= use[b] then return ORDER[use[a]] < ORDER[use[b]] end
    if a.n ~= b.n then return a.n < b.n end
    return a.id < b.id
  end)
  return out, use
end

-- the rows that pass the filters (and the words in the dungeon's loot search, if any)
local function realsShown(words)
  local f, out = filters(), {}
  words = words and words ~= "" and Loot.Lower(words) or nil
  for _, r in ipairs(Loot.RealRows()) do
    local it = Loot.Item(r.id)
    if Loot.Passes(it, f) and (not words or Loot.Lower(it.name):find(words, 1, true)) then out[#out + 1] = r end
  end
  return out
end

-- a label on the left, its figure in a right-aligned column
local function figure(L, label, value, color)
  local r = L:Row(24)
  r:EnableMouse(false)
  r.text:SetPoint("LEFT", 8, 0)
  r.text:SetText(label)
  r.text:SetTextColor(rgba(T.muted))
  r.right:SetPoint("RIGHT", -10, 0)
  r.right:SetText(value)
  r.right:SetTextColor(rgba(color or T.text))
  return r
end

-- the vendor: who, where, the Map button
local function vendorRow(L, v)
  local r = L:Row(ITEM_H + 6, 6)
  r.card:Show()
  r.text:SetPoint("TOPLEFT", 10, -5)
  r.text:SetText(v.name .. (v.title ~= "" and (", " .. v.title) or ""))
  r.sub:SetPoint("TOPLEFT", 10, -22)
  r.sub:SetPoint("RIGHT", -64, 0)
  r.sub:SetText(vendorPlace(v))
  r.sub:SetTextColor(rgba(T.text))
  mapButton(r, { v.name, v.map, v.x, v.y }, v.name)
  r.onEnter = function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(v.name, 1, 1, 1)
    GameTooltip:AddLine(vendorPlace(v), 1, 0.82, 0)
    GameTooltip:AddLine(v.side == "both" and "Sells to Alliance and Horde." or v.side == "A" and "Sells to the Alliance." or "Sells to the Horde.", 0.6, 0.62, 0.68)
    GameTooltip:Show()
  end
  return r
end

local function realTooltip(row, r, inst, lo, have)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
  local it = Loot.Item(r.id)
  if not ok or GameTooltip:NumLines() == 0 then GameTooltip:AddLine(it and it.name or ("Item " .. r.id), qualityColor(it and it.q or 1)) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("Costs", (r.src == "e" and "about " or "") .. r.n .. " Reals" .. (r.gold > 0 and (" and " .. goldText(r.gold)) or ", no gold"), 1, 0.82, 0, 1, 1, 1)
  if have then GameTooltip:AddDoubleLine("You have", have .. " Reals", 1, 0.82, 0, 1, 1, 1) end
  local runs = inst and have and Loot.RunsFor(r.n - have, lo)
  if runs then GameTooltip:AddDoubleLine(inst.name, runs .. " (not verified)", 1, 0.82, 0, 1, 1, 1) end
  GameTooltip:AddLine(r.vendor.name .. ", " .. vendorPlace(r.vendor), 0.6, 0.62, 0.68)
  GameTooltip:AddLine(priceNote(r), 0.6, 0.62, 0.68, true)
  if Loot.Have(r.id) then GameTooltip:AddLine("You have this one.", 0.38, 0.81, 0.53) end
  GameTooltip:AddLine("Shift-click: link in chat.  Ctrl-click: try it on.", 0.6, 0.62, 0.68)
  GameTooltip:Show()
end

-- One item for Reals: cost on the right; left of it what it takes: "Buy now", "about 8 runs" (a dungeon) or
-- "58 more" (the vendor page)
local function realRow(L, r, inst, lo, have, dim)
  local it = Loot.Item(r.id)
  local row = L:Row(ITEM_H)
  row.icon:ClearAllPoints()
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 8, 0)
  row.icon:SetTexture(itemIcon(r.id))
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.icon:SetVertexColor(1, 1, 1)
  row.icon:Show()
  row.right:SetPoint("RIGHT", -10, 0)
  row.right:SetWidth(REALS_W)
  row.right:SetText(realCost(r))
  row.right:SetTextColor(rgba(r.src == "e" and T.muted or T.text))
  row.num:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
  row.num:SetWidth(RUNS_W)
  row.num:SetJustifyH("RIGHT")
  local can = have and have >= r.n
  if can then
    row.num:SetText("Buy now")
    row.num:SetTextColor(rgba(dim and T.muted or GREEN))
  elseif inst then
    row.num:SetText(Loot.RunsFor(r.n - (have or 0), lo) or "")
  elseif have then
    row.num:SetText((r.n - have) .. " more " .. realIcon(12))
  end
  row.text:SetPoint("TOPLEFT", 42, -4)
  row.text:SetPoint("RIGHT", row.num, "LEFT", -12, 0)
  row.text:SetText(it.name)
  row.text:SetTextColor(qualityColor(it.q))
  if dim then row.text:SetAlpha(0.6) else row.text:SetAlpha(1) end
  row.sub:SetPoint("TOPLEFT", 42, -19)
  row.sub:SetPoint("RIGHT", row.num, "LEFT", -12, 0)
  row.sub:SetText(Loot.Describe(it))
  if Loot.Have(r.id) then
    if UI.SetIcon(row.have, "check") then row.have:SetVertexColor(rgba(T.ok)) end
    row.have:ClearAllPoints()
    row.have:SetPoint("RIGHT", row.num, "LEFT", -4, 0)
  end
  row.onEnter = function(self) realTooltip(self, r, inst, lo, have) end
  row.onClick = function() Loot.Click(r.id) end
  return row
end

-- the one verdict line: how many you can buy now, else the cheapest one for your class and what it takes
local function realsVerdict(L, rows, use, have, inst, lo, w)
  local now, cheap = 0, nil
  for _, r in ipairs(rows) do
    if use[r] == 1 then
      if have and have >= r.n then now = now + 1 elseif not cheap then cheap = r end
    end
  end
  local text, color
  if now > 0 then
    text, color = ("You can buy %d of these for your class now."):format(now), GREEN
  elseif cheap then
    local need = cheap.n - (have or 0)
    text = ("Cheapest for your class: %s, %d Reals%s."):format(Loot.Item(cheap.id).name, cheap.n,
      inst and Loot.RunsFor(need, lo) and (": " .. Loot.RunsFor(need, lo) .. " here") or (have and (": " .. need .. " more Reals") or ""))
    color = GOLD
  else
    text, color = "Nothing here for your class.", T.muted
  end
  local r = L:Text(text, w, color)
  U.SetFont(r.text, T.font + 1)
  return r
end

-- inst: the bosses players haven't verified there; nil (the vendor page): in general
local function earnNote(L, w, inst)
  local R = Loot.Reals()
  local seen, bosses
  if inst then seen, bosses = select(3, Loot.RealsFor(inst)) end
  if inst and seen and seen >= bosses then
    L:Text("From what players saw on each boss's first kill of the day.", w, T.muted, true)
  elseif inst and seen and seen > 0 then
    L:Text(("Seen by players for the bosses listed above. Not verified for the others: a player guide says %s."):format(R.earn), w, T.muted, true)
  else
    L:Text("Not verified yet: a player guide says " .. R.earn .. ".", w, T.muted, true)
  end
end

-- A dungeon's Loot tab, the entry under the bosses
function drawReals(inst)
  local L, R = win.items, Loot.Reals()
  local lo, hi = Loot.RealsFor(inst)
  local have = Loot.RealsHave()
  local w = math.max(300, (win.items.child:GetWidth() or 400) - 24)
  local rows, use = byUse(realsShown(U.Trim(win.within:GetText() or "")))
  L:Begin()
  figure(L, "This dungeon pays", (Loot.RealsRunText(inst)))
  -- the bosses players verified, each with what its first kill of the day gave
  for _, b in ipairs(inst.bosses) do
    local a, z = Loot.RealsBoss(b[2])
    if a then
      local n = a == z and tostring(a) or (a .. " to " .. z)
      figure(L, b[1], ("%s %s a kill (seen by players)"):format(n, (a == 1 and z == 1) and "Real" or "Reals"))
    end
  end
  if have then figure(L, "You have", ("%d Reals (you can hold %d)"):format(have, R.cap)) end
  earnNote(L, w, inst)
  L.y = L.y + 6
  realsVerdict(L, rows, use, have, inst, lo, w)
  L.y = L.y + 6
  local vendors = {}
  for _, r in ipairs(rows) do if not vendors[r.vendor] then vendors[r.vendor] = true; vendorRow(L, r.vendor) end end
  if #rows > 0 then L:Heading("What the Reals buy") end
  for _, r in ipairs(rows) do realRow(L, r, inst, lo, have, use[r] == 0) end
  if #rows == 0 then L:Text("Nothing here matches.", 380) end
  L:End()
  local total = #Loot.RealRows()
  win.say:SetText(#rows == total and (total .. " items") or (#rows .. " of " .. total .. " items"))
end

-- The Undermine Real vendor page: everything it sells, your class's first, and the dungeons that pay the most
local function drawVendor()
  local L, R = win.vendorList, Loot.Reals()
  local have = Loot.RealsHave()
  local w = math.max(300, (L.child:GetWidth() or 500) - 24)
  local rows, use = byUse(realsShown())
  local total = #Loot.RealRows()
  win.vendorCount:SetText(#rows == total and (total .. " items") or (#rows .. " of " .. total .. " items"))
  L:Begin()
  for _, v in ipairs(R.vendors) do vendorRow(L, v) end
  if have then figure(L, "You have", ("%d Reals (you can hold %d)"):format(have, R.cap)) end
  realsVerdict(L, rows, use, have, nil, nil, w)
  L.y = L.y + 6
  local heads = { [1] = "For your class", [2] = "Other goods", [0] = "For other classes" }
  for i, r in ipairs(rows) do
    if i == 1 or use[rows[i - 1]] ~= use[r] then L:Heading(heads[use[r]]) end
    realRow(L, r, nil, nil, have, use[r] == 0)
  end
  if #rows == 0 then L:Text("Nothing here matches. The filters above may hide it.", 380) end
  -- the dungeons that pay the most a run
  local pays = {}
  for _, d in ipairs(R.dungeons) do
    local inst = findInstance(d[1])
    if inst then pays[#pays + 1] = { inst = inst, lo = d[2], hi = d[3], all = (d[4] or 0) >= (d[5] or 1) } end
  end
  table.sort(pays, function(a, b) if a.hi ~= b.hi then return a.hi > b.hi end return a.inst.name < b.inst.name end)
  L:Heading("Dungeons that pay the most")
  for _, p in ipairs(pays) do
    local r = L:Row(26)
    r.text:SetPoint("LEFT", 10, 0)
    r.text:SetPoint("RIGHT", -190, 0)
    r.text:SetText(p.inst.name)
    r.num:SetPoint("RIGHT", -150, 0)
    r.num:SetWidth(60)
    r.num:SetJustifyH("RIGHT")
    r.num:SetText(levels(p.inst))
    r.right:SetPoint("RIGHT", -10, 0)
    r.right:SetWidth(136)
    local n = p.lo == p.hi and tostring(p.lo) or (p.lo .. "-" .. p.hi)
    r.right:SetText(((p.all and "" or "about ") .. "%s Reals a run"):format(n))
    r.right:SetTextColor(rgba(T.text))
    r.onEnter = function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(p.inst.name, 1, 1, 1)
      local text, all = Loot.RealsRunText(p.inst)
      GameTooltip:AddLine(text:sub(1, 1):upper() .. text:sub(2) .. (all and "." or " (the rest not verified)."), 1, 0.82, 0, true)
      GameTooltip:AddLine("Click: what its Reals buy, in its Loot tab.", 0.6, 0.62, 0.68)
      GameTooltip:Show()
    end
    r.onClick = function() openDungeon(p.inst, "loot", "reals") end
  end
  earnNote(L, w)
  -- the vendor's quests that give or take Reals, as players' hand-ins saw them
  local any = false
  for _, v in ipairs(R.vendors) do
    for _, q in ipairs(v.quests) do
      if not any then L:Heading(v.name .. "'s quests"); any = true end
      local r = L:Row(ITEM_H)
      r.text:SetPoint("TOPLEFT", 10, -4)
      r.text:SetPoint("RIGHT", -150, 0)
      r.text:SetText(q[2])
      r.sub:SetPoint("TOPLEFT", 10, -19)
      r.sub:SetPoint("RIGHT", -150, 0)
      r.right:SetPoint("RIGHT", -10, 0)
      r.right:SetWidth(136)
      if q[7] == 1 then
        r.right:SetText("takes 1 " .. realIcon(14))
        r.sub:SetText("Gives " .. goldText(q[8]) .. " for a Real")
      else
        r.right:SetText(("gives %d %s"):format(q[4], realIcon(14)))
        -- verified like the site's quest rewards: at least 2 hand-ins gave the same amount
        r.sub:SetText(("Players got %d Reals (%s)"):format(q[4], (q[5] or 0) >= 2 and "seen by players" or "not verified yet"))
      end
      r.right:SetTextColor(rgba(T.text))
      r.onEnter = function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(q[2], 1, 1, 1)
        GameTooltip:AddLine(q[3], 1, 0.82, 0, true)
        GameTooltip:AddLine(self.sub:GetText(), 0.6, 0.62, 0.68)
        GameTooltip:Show()
      end
    end
  end
  L:Text("Prices: what players saw at the vendor, else EG Link's players. ~ marks a price nobody has seen yet.", w, T.muted, true)
  L:End()
end

------------------------------------------------------------------------
-- The left column, the header and the tabs
------------------------------------------------------------------------
-- What the search means: the dungeons it leaves in the list, and whether it is shown as loot (words that aren't a
-- dungeon, or the row under the list that asks for it).
local function searching()
  local text = U.Trim(win.search:GetText() or "")
  if text == "" then return "", false end
  local any = false
  for _, inst in ipairs(D.instances) do if Loot.MatchInstance(inst, text) then any = true break end end
  return text, win.asLoot or not any, any
end

function refreshList()
  local L = win.instances
  local text, asLoot, any = searching()
  local now = chosen()
  L:Begin()
  local function add(inst)
    local r = L:Row(26)
    r.text:SetPoint("LEFT", 10, 0)
    r.text:SetPoint("RIGHT", -46, 0)
    r.text:SetText(shortName(inst))
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetText(levels(inst))
    if inst == now and not asLoot and not win.asVendor then L:Select(r) end
    r.onEnter = function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(inst.name, 1, 1, 1)
      GameTooltip:AddLine((inst.kind == "r" and "Raid" or "Dungeon") .. (inst.players > 0 and (", " .. inst.players .. " players") or "")
        .. (levels(inst) ~= "" and (", level " .. levels(inst)) or ""), 0.6, 0.62, 0.68)
      if inst.forever == 1 then GameTooltip:AddLine("New in WoW Forever", 0.38, 0.81, 0.53) end
      GameTooltip:Show()
    end
    r.onClick = function() openDungeon(inst) end
  end
  local groups = { { "For your level" }, { "Dungeons" }, { "Raids" } }
  for _, inst in ipairs(D.instances) do
    if not any or Loot.MatchInstance(inst, text) then
      local g = groups[inst.kind == "r" and 3 or forYourLevel(inst) and 1 or 2]
      g[#g + 1] = inst
    end
  end
  if any then
    local n, more = #(Loot.Search(text, {}, 200))
    if n > 0 then
      local r = L:Row(30)
      r.text:SetPoint("LEFT", 10, 0)
      r.text:SetPoint("RIGHT", -46, 0)
      r.text:SetText(win.asLoot and "Back to the dungeon" or "Loot with these words")
      r.right:SetPoint("RIGHT", -8, 0)
      r.right:SetText(win.asLoot and "" or (n >= 200 and "200+" or n))
      r.text:SetTextColor(rgba(T.gold))
      if win.asLoot then L:Select(r) end
      r.onClick = function() win.asLoot = not win.asLoot; refresh() end
    end
  end
  -- the vendor for the dungeon currency (not while the search is on)
  if not any and text == "" and Loot.Reals() and #Loot.RealRows() > 0 then
    L:Heading("Vendor")
    local r = L:Row(26)
    r.text:SetPoint("LEFT", 10, 0)
    r.text:SetPoint("RIGHT", -46, 0)
    r.text:SetText("Undermine Real vendor")
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetText(#Loot.RealRows())
    if win.asVendor then L:Select(r) end
    r.onEnter = function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Undermine Real vendor", 1, 1, 1)
      GameTooltip:AddLine(("Everything sold for Tarnished Undermine Reals (%d items), and the dungeons that pay the most."):format(#Loot.RealRows()), 1, 0.82, 0, true)
      GameTooltip:Show()
    end
    r.onClick = function() win.asVendor = true; refresh(); win.vendorList:Top() end
  end
  for _, g in ipairs(groups) do
    if #g > 1 then
      L:Heading(g[1])
      for i = 2, #g do add(g[i]) end
    end
  end
  L:End()
end

-- "Runs this hour 2 of 5", when EverlookDB Lockouts is there to count them
local function runsText(inst)
  local page = UI.homePages and UI.homePages.EverlookDBLockouts
  if inst.kind == "r" or not (page and page.runs) then return nil end
  local ok, n, cap = pcall(page.runs, inst.map)
  if ok and type(n) == "number" and type(cap) == "number" then return ("Runs this hour  |cffeb85b8%d of %d|r"):format(n, cap) end
end

local function hasMap(inst) return DMap ~= nil and ns.DungeonMapData[inst.map] ~= nil end

local function currentTab(inst)
  local tab = S().tab or "quests"
  if tab == "quests" and not (plan and plan.total > 0) then tab = "loot" end
  if tab == "map" and not hasMap(inst) then tab = "loot" end
  return tab
end

local function drawHeader(inst)
  win.name:SetText(inst.name)
  local parts = {}
  if levels(inst) ~= "" then parts[#parts + 1] = "Level " .. levels(inst) end
  if inst.kind == "r" then parts[#parts + 1] = "Raid" end
  if inst.players > 0 and inst.players ~= 5 then parts[#parts + 1] = inst.players .. " players" end
  local d = DQ and DQ.ForInstance(inst.name)
  local map, x, y
  if d then map, x, y = DQ.Entrance(d) end
  if map then parts[#parts + 1] = ("Entrance: %s %.1f, %.1f"):format(DQ.ZoneName(map), x, y) end
  win.line:SetText(table.concat(parts, "  \194\183  "))
  win.door:SetShown(map ~= nil)
  win.door.spot = map and { map, x, y, inst.name } or nil
  local runs = runsText(inst)
  win.runs:SetShown(runs ~= nil)
  if runs then
    win.runs.text:SetText(runs)
    win.runs:SetWidth((win.runs.text:GetStringWidth() or 120) + 20)
  end
end

local function drawTabs(inst, tab)
  local at
  for _, t in ipairs({ win.tabQuests, win.tabLoot, win.tabMap }) do
    local on = t.key == "loot" or (t.key == "quests" and plan and plan.total > 0) or (t.key == "map" and hasMap(inst))
    t:SetShown(on and true or false)
    if on then
      t:ClearAllPoints()
      if at then t:SetPoint("BOTTOMLEFT", at, "BOTTOMRIGHT", 0, 0) else t:SetPoint("BOTTOMLEFT", win.strip, "BOTTOMLEFT", 4, 0) end
      at = t
      if t.key == "quests" then
        t.value:SetText(plan.open > 0 and ("|cffffd200" .. plan.open .. "|r") or "")
        t.desc = ("%d to pick up, finish or turn in now; %d of %d done."):format(plan.open, plan.done, plan.total)
      end
      t:FitWidth()
      t:SetActive(t.key == tab)
    end
  end
end

local function refreshFilters()
  local s = S()
  local function label(list, v) for _, o in ipairs(list) do if o.value == v then return o.text end end return list[1].text end
  for _, bar in ipairs(win.filterBars) do
    bar.slotValue:SetText(label(Loot.SLOTS, s.slot or "any"))
    bar.armorValue:SetText(label(Loot.ARMORS, s.armor or "any"))
    bar.mine.label:SetTextColor(rgba(s.mine and T.accent or T.text))
    bar.mine.border:SetColor(rgba(s.mine and T.accent or T.border))
  end
end

-- The right side: the dungeon's tab, or the loot found.
function refreshBody(fresh)
  local text, asLoot = searching()
  local vendor = not asLoot and text == "" and win.asVendor and Loot.Reals() ~= nil
  win.results:SetShown(asLoot)
  win.vendor:SetShown(vendor)
  win.page:SetShown(not asLoot and not vendor)
  refreshFilters()
  if asLoot then drawFound(text) return end
  if vendor then drawVendor() return end
  local inst = chosen()
  questPlan(inst, fresh)
  local tab = currentTab(inst)
  drawHeader(inst)
  drawTabs(inst, tab)
  win.questPane:SetShown(tab == "quests")
  win.lootPane:SetShown(tab == "loot")
  win.mapPane:SetShown(tab == "map")
  if tab == "quests" then
    win.say:SetText(("%d of %d quests done"):format(plan.done, plan.total))
    drawDetail(drawSteps(), inst)
  elseif tab == "loot" then
    drawBosses(inst)
    drawLoot(inst)
  else
    win.say:SetText("Drag to move, mouse wheel to zoom")
    local npcs = {}
    for _, b in ipairs(inst.bosses) do npcs[#npcs + 1] = b[2] end
    win.map:SetMap(inst.map, npcs)
  end
end

function refresh(fresh)
  if not win or not Main.IsShown() or not win:IsShown() then return end
  refreshList()
  refreshBody(fresh)
end

-- Shows a dungeon (its tab and boss, if given) and ends the search.
function openDungeon(inst, tab, boss)
  local s = S()
  if s.instance ~= inst.id then
    s.boss, win.step, win.detailKey = 0, nil, nil
    win.within:SetText("")
  end
  s.instance = inst.id
  if tab then s.tab = tab end
  if boss then s.boss = boss end
  win.asLoot, win.asVendor = nil, nil
  if win.search:GetText() ~= "" then win.search:SetText("") end
  refresh(true)
  win.steps:Top(); win.items:Top(); win.bosses:Top()
end

------------------------------------------------------------------------
-- Building it
------------------------------------------------------------------------
-- A search box: a muted hint while empty, a magnifier, and an x at the right end that clears it (Esc does the same: an
-- open filter list closes first, then the text clears, then the box lets go).
local function searchBox(parent, width, hintText, xText, onChange)
  local box = UI.EditBox(parent, width, 26)
  local hint = UI.Text(box, T.font, T.muted)
  hint:SetPoint("LEFT", 26, 0)
  hint:SetPoint("RIGHT", -8, 0)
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
    GameTooltip:AddLine("Clear the search", 1, 1, 1)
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
    if win and win:IsShown() then onChange() end
  end)
  box:SetScript("OnEscapePressed", function(self)
    if UI.PopupEscape and UI.PopupEscape() then return end
    if self:GetText() ~= "" then self:SetText("") else self:ClearFocus() end
  end)
  return box
end

-- My class, armor and slot, from the right edge of parent leftwards.
local function filterBar(parent, y)
  local bar = {}
  local slot, slotV = UI.DropButton(parent, T, 150)
  slot:SetPoint("TOPRIGHT", 0, y)
  slot:SetScript("OnClick", function(self)
    UI.OpenPopup(self, Loot.SLOTS, S().slot or "any", function(v) S().slot = v; refreshBody() end)
  end)
  local armor, armorV = UI.DropButton(parent, T, 110)
  armor:SetPoint("RIGHT", slot, "LEFT", -8, 0)
  armor:SetScript("OnClick", function(self)
    UI.OpenPopup(self, Loot.ARMORS, S().armor or "any", function(v) S().armor = v; refreshBody() end)
  end)
  bar.mine = UI.Button(parent, "My class", function() S().mine = not S().mine or nil; refreshBody() end, 80)
  bar.mine:SetPoint("RIGHT", armor, "LEFT", -8, 0)
  UI.Tooltip(bar.mine, "My class", "Only what your class can wear and use: its armor type, weapons it can learn, and items made for it.")
  bar.slot, bar.slotValue, bar.armor, bar.armorValue = slot, slotV, armor, armorV
  win.filterBars[#win.filterBars + 1] = bar
  return bar
end

local function pane()
  local p = CreateFrame("Frame", nil, win.page)
  p.eluiTheme = T
  p:SetPoint("TOPLEFT", win.strip, "BOTTOMLEFT", 8, -8)
  p:SetPoint("BOTTOMRIGHT", -8, 8)
  p:Hide()
  return p
end

local function build(body)
  win = CreateFrame("Frame", "EverlookDBLootWindow", body)
  win.eluiTheme = T
  win.filterBars = {}

  -- left: the search and the dungeons
  win.search = searchBox(win, LEFT_W, "Search dungeons and loot", "Back to the dungeon you were on. Esc does the same.", function()
    win.asLoot = nil
    refresh(); win.instances:Top(); win.found:Top()
  end)
  win.search:SetPoint("TOPLEFT", 0, -2)
  win.search:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    local text, asLoot = searching()
    if text == "" or asLoot then return end
    for _, inst in ipairs(D.instances) do if Loot.MatchInstance(inst, text) then openDungeon(inst) return end end
  end)
  local left = panel(win)
  left:SetPoint("TOPLEFT", 0, -36)
  left:SetPoint("BOTTOMLEFT", 0, 0)
  left:SetWidth(LEFT_W)
  win.instances = listIn(left)

  -- right: the dungeon
  local page = panel(win)
  page:SetPoint("TOPLEFT", LEFT_W + 8, 0)
  page:SetPoint("BOTTOMRIGHT", 0, 0)
  win.page = page
  local hero = CreateFrame("Frame", nil, page)
  hero.eluiTheme = T
  hero:SetPoint("TOPLEFT", 0, 0)
  hero:SetPoint("TOPRIGHT", 0, 0)
  hero:SetHeight(HERO_H)
  if UI.BannerBackdrop then
    win.banner = UI.BannerBackdrop(hero, HERO_H, T)
    win.banner:Set("Interface\\AddOns\\" .. ADDON .. "\\Media\\DungeonsBanner")
  end
  win.name = UI.Text(hero, 20, T.text)
  win.name:SetPoint("TOPLEFT", 14, -14)
  win.name:SetWordWrap(false)
  win.line = UI.Text(hero, T.font, T.text)
  win.line:SetPoint("BOTTOMLEFT", 14, 14)
  win.line:SetWordWrap(false)
  win.door = UI.Button(hero, "Map", function(self) if self.spot then DQ.Pin(unpack(self.spot)) end end, 46)
  win.door:SetHeight(20)
  win.door:SetPoint("LEFT", win.line, "RIGHT", 10, 0)
  UI.Tooltip(win.door, "Map", "Puts the entrance on your world map (and in TomTom, if you have it). Once more takes it off.")
  win.runs = CreateFrame("Button", nil, hero)
  win.runs:SetPoint("TOPRIGHT", -12, -12)
  win.runs:SetSize(140, 24)
  U.RoundBox(win.runs, 4, { T.bg[1], T.bg[2], T.bg[3], 0.8 }, T.border)
  win.runs.text = UI.Text(win.runs, T.fontSmall, T.text)
  win.runs.text:SetPoint("CENTER")
  win.runs:SetScript("OnClick", function() Main.OpenAddon("EverlookDBLockouts") end)
  UI.Tooltip(win.runs, "Runs this hour", "From EverlookDB Lockouts. Click to open it.")

  local strip = UI.TabStrip(page, T)
  strip:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, 0)
  strip:SetPoint("TOPRIGHT", hero, "BOTTOMRIGHT", 0, 0)
  win.strip = strip
  local function tab(key, label)
    local t = UI.Tab(strip, T, function()
      S().tab = key
      refreshBody(key == "quests")
    end)
    t.key = key
    t.label:SetText(label)
    return t
  end
  win.tabQuests, win.tabLoot, win.tabMap = tab("quests", "Quests"), tab("loot", "Loot"), tab("map", "Map")
  win.say = UI.Text(strip, T.fontSmall, T.muted)
  win.say:SetPoint("RIGHT", -12, 1)
  win.say:SetJustifyH("RIGHT")
  win.say:SetWordWrap(false)

  -- Quests: the steps, and the chosen quest
  win.questPane = pane()
  local det = panel(win.questPane)
  det:SetPoint("TOPRIGHT", 0, 0)
  det:SetPoint("BOTTOMRIGHT", 0, 0)
  det:SetWidth(DETAIL_W)
  det.bg:SetVertexColor(rgba(T.surface))
  win.detail = listIn(det)
  local steps = CreateFrame("Frame", nil, win.questPane)
  steps.eluiTheme = T
  steps:SetPoint("TOPLEFT", 0, 0)
  steps:SetPoint("BOTTOMRIGHT", det, "BOTTOMLEFT", -4, 0)
  win.steps = List(steps)

  -- Loot: this dungeon's filters, the bosses, the items
  win.lootPane = pane()
  local bar = filterBar(win.lootPane, 0)
  win.mine = bar.mine
  win.within = searchBox(win.lootPane, 200, "Search this dungeon's loot", "Shows all of it again. Esc does the same.", function()
    refreshBody(); win.items:Top()
  end)
  win.within:SetPoint("TOPLEFT", 0, 0)
  win.within:SetPoint("RIGHT", bar.mine, "LEFT", -8, 0)
  win.within:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  local bosses = CreateFrame("Frame", nil, win.lootPane)
  bosses.eluiTheme = T
  bosses:SetPoint("TOPLEFT", 0, -34)
  bosses:SetPoint("BOTTOMLEFT", 0, 0)
  bosses:SetWidth(BOSS_W)
  win.bosses = List(bosses)
  local items = CreateFrame("Frame", nil, win.lootPane)
  items.eluiTheme = T
  items:SetPoint("TOPLEFT", BOSS_W + 8, -34)
  items:SetPoint("BOTTOMRIGHT", 0, 18)
  win.items = List(items)
  win.foot = UI.Text(win.lootPane, T.fontSmall, T.muted)
  win.foot:SetPoint("BOTTOMLEFT", BOSS_W + 16, 0)
  win.foot:SetText("Shift-click links an item, Ctrl-click tries it on. ~ marks an estimate.")

  -- Map
  win.mapPane = pane()
  if DMap then
    win.map = DMap.NewView(win.mapPane, T)
    win.map:SetPoint("TOPLEFT", 0, 0)
    win.map:SetPoint("BOTTOMRIGHT", 0, 18)
    local key = UI.Text(win.mapPane, T.fontSmall, T.muted)
    key:SetPoint("BOTTOMLEFT", 0, 0)
    key:SetText("Yellow: your quests.  Red: bosses.  Green: ways in.")
  end

  -- loot found in every dungeon, in the dungeon's place
  local results = panel(win)
  results:SetPoint("TOPLEFT", LEFT_W + 8, 0)
  results:SetPoint("BOTTOMRIGHT", 0, 0)
  results:Hide()
  win.results = results
  win.foundTitle = UI.Text(results, T.font + 1, T.gold)
  win.foundTitle:SetPoint("TOPLEFT", 14, -14)
  win.foundTitle:SetPoint("RIGHT", -120, 0)
  win.foundTitle:SetWordWrap(false)
  win.foundCount = UI.Text(results, T.fontSmall, T.muted)
  win.foundCount:SetPoint("TOPRIGHT", -14, -15)
  local tools = CreateFrame("Frame", nil, results)
  tools.eluiTheme = T
  tools:SetPoint("TOPLEFT", 14, -38)
  tools:SetPoint("TOPRIGHT", -12, -38)
  tools:SetHeight(26)
  win.foundBar = filterBar(tools, 0)
  local hint = UI.Text(tools, T.fontSmall, T.muted)
  hint:SetPoint("LEFT", 0, 0)
  hint:SetText("Click an item to open its dungeon.")
  local list = CreateFrame("Frame", nil, results)
  list.eluiTheme = T
  list:SetPoint("TOPLEFT", 8, -72)
  list:SetPoint("BOTTOMRIGHT", -4, 8)
  win.found = List(list)

  -- the Undermine Real vendor page, in the dungeon's place
  local vendor = panel(win)
  vendor:SetPoint("TOPLEFT", LEFT_W + 8, 0)
  vendor:SetPoint("BOTTOMRIGHT", 0, 0)
  vendor:Hide()
  win.vendor = vendor
  local vTitle = UI.Text(vendor, T.font + 1, T.gold)
  vTitle:SetPoint("TOPLEFT", 14, -14)
  vTitle:SetText("Undermine Real vendor")
  win.vendorCount = UI.Text(vendor, T.fontSmall, T.muted)
  win.vendorCount:SetPoint("TOPRIGHT", -14, -15)
  local vTools = CreateFrame("Frame", nil, vendor)
  vTools.eluiTheme = T
  vTools:SetPoint("TOPLEFT", 14, -38)
  vTools:SetPoint("TOPRIGHT", -12, -38)
  vTools:SetHeight(26)
  filterBar(vTools, 0)
  local vHint = UI.Text(vTools, T.fontSmall, T.muted)
  vHint:SetPoint("LEFT", 0, 0)
  vHint:SetText("Costs in Tarnished Undermine Reals " .. realIcon(12))
  local vList = CreateFrame("Frame", nil, vendor)
  vList.eluiTheme = T
  vList:SetPoint("TOPLEFT", 8, -72)
  vList:SetPoint("BOTTOMRIGHT", -4, 8)
  win.vendorList = List(vList)

  win:SetScript("OnShow", function() refresh(true) end)
  -- bags changed (the ticks), items the game just loaded (names, icons), quests accepted, finished and turned in: one
  -- redraw a moment later, not one each
  win:SetScript("OnEvent", function(self)
    if not self:IsShown() or self.redraw then return end
    self.redraw = true
    C_Timer.After(0.3, function() self.redraw = nil; if self:IsShown() then refreshBody() end end)
  end)
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP",
    "CURRENCY_DISPLAY_UPDATE" }) do win:RegisterEvent(e) end
  -- Esc on the window: a search ends first (back to the dungeon you were on), then the box lets go; only then does the
  -- window close
  win.escape = function()
    for _, box in ipairs({ win.search, win.within }) do
      if box:IsVisible() and box:GetText() ~= "" then box:SetText(""); box:ClearFocus() return true end
    end
    for _, box in ipairs({ win.search, win.within }) do if box:HasFocus() then box:ClearFocus() return true end end
    if win.asVendor then win.asVendor = nil; refresh() return true end -- the vendor page: back to the dungeon
  end
  return win
end

Main.AddPage("dungeons", {
  title = "Dungeons", icon = "bag",
  subtitle = "What to do, what drops and where, for WoW Forever's dungeons and raids.",
  footer = D.credit or "",
  build = build,
  show = function() refresh() end,
  escape = function() return win and win.escape and win.escape() end,
})

------------------------------------------------------------------------
-- Opening it
------------------------------------------------------------------------
function Loot.Refresh() refresh() end
function Loot.IsShown() return win ~= nil and Main.IsShown() and Main.Current() == "dungeons" end

-- the dungeon you are in, if it is on the list
local function insideOf()
  local _, kind, _, _, _, _, _, mapID = GetInstanceInfo()
  if not ((kind == "party" or kind == "raid") and mapID) then return nil end
  local first
  for _, inst in ipairs(D.instances) do
    if inst.map == mapID then
      if inst.id == S().instance then return inst end -- the wing you had chosen
      first = first or inst
    end
  end
  return first
end

-- Opens the page. text: a dungeon opens it, anything else is searched in all loot ("/edb loot vancleef").
function Loot.Open(text, tab)
  Main.Frame()
  text = U.Trim(text or "")
  local match, many
  if text ~= "" then
    for _, inst in ipairs(D.instances) do
      if Loot.MatchInstance(inst, text) then
        if match then many = true else match = inst end
      end
    end
  end
  Main.Open("dungeons")
  if text ~= "" then
    openDungeon(match or chosen(), match and (tab or "loot") or tab)
    if many or not match then win.search:SetText(text); refresh() end
  else
    openDungeon(insideOf() or chosen(), tab)
  end
end

-- Opens dungeon name (nil: the one you're in, or the last one) on a tab: "quests", "loot" (also when none is given) or
-- "map". Other EverlookDB addons come here through EverlookUI's UI.OpenHomeDungeon.
function Loot.OpenDungeon(name, view)
  Main.Frame()
  Main.Open("dungeons")
  openDungeon(name and Loot.FindInstance(name) or insideOf() or chosen(), view or "loot")
  return true
end

function Loot.Toggle(tab)
  if Loot.IsShown() and (not tab or S().tab == tab or (tab == "loot" and win.tabLoot.active)) then Main.Frame():Hide()
  else Loot.Open(nil, tab) end
end

UI.RegisterHome({
  openDungeon = Loot.OpenDungeon,
  dungeonsShown = Loot.IsShown,
  dungeonOf = DQ and DQ.DungeonOf or nil, -- the dungeon a quest belongs to, by quest ID (or nil)
  openMap = DMap and function(name) return DMap.Command(name or "") end or nil,
})
