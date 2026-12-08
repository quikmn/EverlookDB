-- EverlookDB: the main window (/edb), the home of every EverlookDB addon. A column on the left: Dungeons (loot and
-- quests, Loot.lua), then "Your addons" (each installed EverlookDB addon: its page, with one-click rows into that
-- addon's own window, from EverlookUI's home pages), then a folded "More from us" (the ones you don't have, or have
-- turned off). The right side shows the chosen page.
--   M.AddPage(id, { title, subtitle, icon, build = fn(body) -> page frame, show = fn(), footer = text })
--   M.Open(id) / M.OpenAddon(folder) / M.Toggle() / M.IsShown()
-- The title bar has the name and the page's line, a gear (the settings window) and close; the footer says whether game data is being
-- shared with EverlookDB (a click opens its page in the settings).
local ADDON, ns = ...
local UI = LibStub("EverlookUI-1")
local U = UI.Util
local app = ns.app
if not app then return end

local M = { pages = {}, order = {} }
ns.Main = M

local T = app.T or UI.MakeTheme({ 1.0, 0.824, 0.0 })
-- One size for every page, so switching pages never makes the window jump: as wide as the widest page needs (Auctions'
-- pages: 868 + the left column), tall enough for Crafting's guide. You resize it from the bottom right corner; it
-- keeps the size you leave it at (never smaller than MIN_W x MIN_H).
local W, H = 1050, 836
local MIN_W, MIN_H = 1050, 560
local HEAD, FOOT = (UI.TITLEBAR_H or 28) + 10, 34 -- under the title bar
M.NAV_W = 150 -- the left column: Dungeons, your addons, more from us
local NAV_ROW = 28

local frame, current

local function rgba(c) return c[1], c[2], c[3], c[4] or 1 end

local function S()
  local s = EverlookDBSettings
  if type(s) ~= "table" then return {} end
  if type(s.main) ~= "table" then s.main = {} end
  return s.main
end

function M.AddPage(id, def)
  def.id = id
  M.pages[id] = def
  M.order[#M.order + 1] = def
  return def
end

-- "Sharing game data with EverlookDB: on  ·  3146 NPCs, 1049 quests"
function M.SharingText()
  local on = not (ns.IsPaused and ns.IsPaused())
  local dot = on and "|cff62cf88\226\151\143|r" or "|cff8d94a3\226\151\143|r"
  local line = dot .. " Sharing game data with EverlookDB: " .. (on and "on" or "off")
  local ok, s = pcall(ns.Status)
  if on and ok and type(s) == "table" then
    line = line .. ("  |cff8d94a3\194\183  you've added %d NPCs, %d quests|r"):format(s.npcs or 0, s.quests or 0)
  end
  return line
end

local function refreshFooter()
  if not frame then return end
  frame.sharing.text:SetText(M.SharingText())
  frame.sharing:SetWidth(math.min(560, (frame.sharing.text:GetStringWidth() or 300) + 16))
  local p = current and M.pages[current]
  frame.credit:SetText(p and p.footer or "")
end
M.RefreshFooter = refreshFooter

-- The window's size: the one you gave it (or W x H, at most the screen's height), the same on every page. Only a window
-- drawn inside that needs more than that makes it bigger, for as long as it's shown. The top left corner stays put.
local function applySize()
  if not frame then return end
  -- never re-anchor while you drag it: that made the window jump to the side; it fits when you let go
  if frame.moving or frame.sizing then frame.fitLater = true return end
  local size = S().size
  local screenH = (UIParent and UIParent:GetHeight() or 1080) - 60
  local w = math.max(MIN_W, type(size) == "table" and tonumber(size[1]) or W)
  local h = math.max(MIN_H, type(size) == "table" and tonumber(size[2]) or math.min(H, screenH))
  if current == "addon" then
    if M.fitW then w = math.max(w, M.fitW + M.NAV_W + 32) end
    if M.fitH then h = math.max(h, M.fitH + HEAD + FOOT) end
  end
  -- never as big as the screen: a window as tall as the screen can't be moved up or down, and the game snaps it back
  -- to the top at every pull (a 1080p game window without a UI scale is only 768 tall). It keeps 60 to spare.
  local sw, shh = (UIParent and UIParent:GetWidth() or 1920), (UIParent and UIParent:GetHeight() or 1080)
  w = math.min(w, sw - 60)
  h = math.min(h, shh - 60)
  local cw, ch = frame:GetWidth(), frame:GetHeight()
  if not (cw and ch and math.abs(cw - w) < 1 and math.abs(ch - h) < 1) then
    local l, t = frame:GetLeft(), frame:GetTop()
    if l and t then
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    end
    frame:SetSize(w, h)
  end
  M.KeepOnScreen()
end

-- A window that grew past the bottom or right edge of the screen is moved back up/left right away. The game keeps it
-- on the screen anyway as soon as you drag it, which made it jump up at the first pull.
function M.KeepOnScreen()
  if not frame or frame.moving or frame.sizing then return end
  local l, t, w, h = frame:GetLeft(), frame:GetTop(), frame:GetWidth(), frame:GetHeight()
  if not (l and t and w and h) then return end
  local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
  local nl, nt = l, t
  if nt - h < 0 then nt = h end
  if nt > sh then nt = sh end
  if nl + w > sw then nl = sw - w end
  if nl < 0 then nl = 0 end
  if math.abs(nl - l) < 0.5 and math.abs(nt - t) < 0.5 then return end
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", nl, nt)
  local p, _, rp, x, y = frame:GetPoint()
  S().point = { p, rp, x, y }
end
M.ApplySize = applySize

local function showPage(id)
  local p = M.pages[id] or M.pages.dungeons or M.order[1]
  if p and p.id == "addon" and not S().folder then p = M.pages.dungeons or p end
  if not p then return end
  current = p.id
  S().page = p.id
  applySize()
  if M.PaintNav then M.PaintNav() end
  for _, q in ipairs(M.order) do
    if q.frame then q.frame:SetShown(q == p) end
  end
  if not p.frame then
    p.frame = p.build(frame.body)
    p.frame:SetAllPoints(frame.body)
  end
  p.frame:Show()
  frame.titleBar:SetSub((type(p.subtitle) == "function" and p.subtitle()) or (type(p.subtitle) == "string" and p.subtitle) or "")
  refreshFooter()
  if p.show then p.show() end
end

------------------------------------------------------------------------
-- The left column: Dungeons, your addons, more from us
------------------------------------------------------------------------
local function hiddenSet()
  local s = S()
  if type(s.hidden) ~= "table" then s.hidden = {} end
  return s.hidden
end

-- The addons the column lists: yours (installed and on) and more (not installed, turned off). EverlookDB itself is
-- the window, so it isn't listed.
function M.Lists()
  return UI.HomeLists(hiddenSet(), { [ADDON] = true })
end

local function navRow(nav, i)
  nav.rows = nav.rows or {}
  local b = nav.rows[i]
  if b then return b end
  b = CreateFrame("Button", nil, nav)
  b:SetHeight(NAV_ROW)
  b.hover = U.Round(b, 5, "BACKGROUND")
  b.hover:SetAllPoints(b)
  b.hover:SetVertexColor(T.surfaceHi[1], T.surfaceHi[2], T.surfaceHi[3], 0.6)
  b.hover:Hide()
  b.bg = U.Round(b, 5, "BACKGROUND", 1)
  b.bg:SetAllPoints(b)
  b.bg:SetVertexColor(rgba(T.accentDim))
  b.bg:Hide()
  b.bar = U.Solid(b, "ARTWORK", rgba(T.accent))
  b.bar:SetSize(3, 14)
  b.bar:SetPoint("LEFT", 0, 0)
  b.bar:Hide()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(14, 14)
  b.icon:SetPoint("LEFT", 10, 0)
  b.badge = UI.Text(b, T.fontSmall, T.muted)
  b.badge:SetPoint("RIGHT", -8, 0)
  b.badge:SetJustifyH("RIGHT")
  b.badge:SetWordWrap(false)
  b.text = UI.Text(b, T.font, T.muted)
  b.text:SetPoint("LEFT", 32, 0)
  b.text:SetPoint("RIGHT", b.badge, "LEFT", -4, 0)
  b.text:SetWordWrap(false)
  b:SetScript("OnEnter", function(self)
    if not self.active then self.hover:Show(); self.text:SetTextColor(rgba(T.text)) end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.tipTitle or self.text:GetText() or "", 1, 1, 1)
      GameTooltip:AddLine(self.tip, 0.6, 0.62, 0.68, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.hover:Hide()
    if not self.active then self.text:SetTextColor(rgba(T.muted)) end
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", function(self) if self.onClick then self.onClick(self) end end)
  nav.rows[i] = b
  return b
end

local function navHead(nav, i)
  nav.heads = nav.heads or {}
  local h = nav.heads[i]
  if not h then
    h = UI.Text(nav, T.fontSmall, T.muted)
    nav.heads[i] = h
  end
  return h
end

-- the lit row: Dungeons, or the addon shown on the right
local function isActive(key)
  if key == "dungeons" then return current == "dungeons" end
  return current == "addon" and S().folder == key
end

function M.PaintNav()
  local nav = frame and frame.nav
  if not nav or not nav.rows then return end
  for _, b in ipairs(nav.rows) do
    if b:IsShown() and b.key then
      local on = isActive(b.key)
      b.active = on
      b.bg:SetShown(on)
      b.bar:SetShown(on)
      b.text:SetTextColor(rgba(on and T.accent or T.muted))
      b.text:SetAlpha((b.dim and not on) and 0.75 or 1)
      -- each addon's own colour on its icon (a quiet version unless it's the one shown)
      local c = b.color or T.accent
      b.icon:SetVertexColor(c[1], c[2], c[3], on and 1 or (b.dim and 0.45 or 0.8))
    end
  end
end

-- Draws the column again (on open, when an addon hands over its page, when one is hidden or turned on).
function M.RefreshNav()
  local nav = frame and frame.nav
  if not nav then return end
  local yours, more = M.Lists()
  local y, r, h = 0, 0, 0
  local function row(key, label, icon, badge, onClick, dim, tip, color)
    r = r + 1
    local b = navRow(nav, r)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    b:SetPoint("RIGHT", nav, "RIGHT", 0, 0)
    y = y + NAV_ROW + 2
    b.key, b.onClick, b.dim, b.tip, b.tipTitle, b.color = key, onClick, dim, tip, nil, color
    b.text:SetText(label)
    b.badge:SetText(badge or "")
    if not UI.SetIcon(b.icon, icon or "puzzle") then b.icon:Hide() end
    b.icon:SetVertexColor(rgba(T.muted))
    b.text:SetTextColor(rgba(T.muted))
    b.active = false
    b.bg:Hide(); b.bar:Hide()
    b:Show()
    return b
  end
  local function head(text)
    h = h + 1
    local fs = navHead(nav, h)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 10, -(y + 10))
    fs:SetText(text)
    fs:Show()
    y = y + 28
  end
  row("dungeons", "Dungeons", "bag", nil, function() M.Open("dungeons") end)
  if #yours > 0 then
    head("YOUR ADDONS")
    for _, it in ipairs(yours) do
      local page = UI.homePages[it.folder]
      local badge = page and page.badge and UI.HomeValue(page.badge) or nil
      row(it.folder, it.entry.short or it.folder, (page and page.icon) or it.entry.icon, badge and tostring(badge) or nil,
        function()
          -- a click on the addon you're already on: back from the tab that's drawn to its list
          local v = M.View()
          if isActive(it.folder) and v and v.ShowList and v:IsVisible() and v:ShowList() then return end
          M.OpenAddon(it.folder)
        end, false, it.entry.what, UI.FamilyColor and UI.FamilyColor(it.folder, T) or nil)
    end
  end
  -- the ones you hid with "Hide this" come back with one click
  local _, all = UI.HomeLists({}, { [ADDON] = true })
  local nHidden = #all - #more
  local function hiddenRow()
    local b = row(nil, "Show hidden (" .. nHidden .. ")", "refresh", nil, function()
      S().hidden = {}
      S().moreOpen = true
      M.RefreshNav()
    end, true, "Puts back the addons you hid with \"Hide this\".")
    b.tipTitle = "Show hidden"
  end
  if #more == 0 and nHidden > 0 then y = y + 6; hiddenRow() end
  if #more > 0 then
    local open = S().moreOpen
    y = y + 6
    local b = row(nil, "More from us (" .. #more .. ")", open and "minus" or "plus", nil, function()
      S().moreOpen = not S().moreOpen
      M.RefreshNav()
    end, true, "EverlookDB addons you don't have, or have turned off.")
    b.tipTitle = "More from us"
    if open then
      for _, it in ipairs(more) do
        local chip = (it.state == "off" and "off") or (it.state == "broken" and "not started") or nil
        row(it.folder, it.entry.short or it.folder, it.entry.icon, chip, function() M.OpenAddon(it.folder) end, true, it.entry.what,
          UI.FamilyColor and UI.FamilyColor(it.folder, T) or nil)
      end
      if nHidden > 0 then hiddenRow() end
    end
  end
  for i = r + 1, #(nav.rows or {}) do nav.rows[i]:Hide(); nav.rows[i].key = nil end
  for i = h + 1, #(nav.heads or {}) do nav.heads[i]:Hide() end
  nav:SetHeight(math.max(1, y))
  if nav.scroll and nav.scroll.UpdateBar then nav.scroll.UpdateBar() end
  M.PaintNav()
end

function M.BuildNav(f)
  local side = CreateFrame("Frame", nil, f)
  side.eluiTheme = T
  side:SetPoint("TOPLEFT", 12, -HEAD)
  side:SetPoint("BOTTOMLEFT", 12, FOOT)
  side:SetWidth(M.NAV_W - 12)
  local scroll = UI.ScrollPage(side)
  f.navSide = side
  f.nav = scroll.child
  f.nav.scroll = scroll
end

-- An addon's page on the right (installed, turned off or not installed).
function M.OpenAddon(folder)
  S().folder = folder
  M.Open("addon")
end

local view
M.AddPage("addon", {
  title = "Your addons", icon = "puzzle",
  subtitle = function()
    local e = UI.FamilyEntry(S().folder)
    return e and e.name or ""
  end,
  build = function(body)
    view = UI.HomeView(body, {
      -- a window drawn in the page needs room: the window grows to fit it (and back when it's gone)
      fit = function(w, h)
        M.fitW, M.fitH = w, h
        applySize()
      end,
      -- the tab shown last, per addon
      store = function()
        local s = S()
        if type(s.tabs) ~= "table" then s.tabs = {} end
        return s.tabs
      end,
      onHide = function(folder)
        hiddenSet()[folder] = true
        if S().folder == folder then S().folder = nil; M.Open("dungeons") end
        M.RefreshNav()
      end,
      onChange = function() M.RefreshNav() end,
    })
    return view
  end,
  show = function() if view and S().folder then view:ShowAddon(S().folder) end end,
  -- Esc: what's drawn in the page gets a go first (an addon's own steps: a picker closes, a filter clears, an edit is
  -- cancelled); only then does the window close
  escape = function() return view and view.Escape and view:Escape() or false end,
})
M.View = function() return view end

-- an addon that hands over its page after the window was drawn gets its row now
UI.OnHomePage(function()
  if frame and frame:IsShown() then M.RefreshNav() end
end)

local function build()
  frame = CreateFrame("Frame", "EverlookDBMainWindow", UIParent)
  frame.eluiTheme = T
  frame:SetSize(W, H)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  -- moving: our own, not the game's. The window follows the mouse from where you took it and stays on the screen by
  -- itself; the game's mover (StartMoving with clamping) snapped it to the side or the top whenever it thought the
  -- window was off the screen. One move at a time; it always ends (letting go anywhere, the button no longer held, or
  -- the window closing), and afterwards the window is held by its top left corner.
  frame:SetClampedToScreen(false)
  local mover = CreateFrame("Frame")
  mover:Hide()
  local function stopMoving(self)
    if not self.moving then return end
    self.moving = nil
    mover:Hide()
    local l, t = self:GetLeft(), self:GetTop()
    if l and t then
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    end
    if self.fitLater then self.fitLater = nil; applySize() end
    M.KeepOnScreen()
    local p, _, rp, x, y = self:GetPoint()
    S().point = { p, rp, x, y }
  end
  M.StopMoving = function() stopMoving(frame) end
  -- where the window goes for the cursor at (cx, cy): the same offset as when you took it, kept on the screen
  function M.MoveTo(cx, cy)
    local d = frame.drag
    if not d then return end
    local s = frame:GetEffectiveScale() or 1
    if s <= 0 then s = 1 end
    local l = d.l + (cx - d.x) / s
    local t = d.t + (cy - d.y) / s
    local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
    local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
    if l + w > sw then l = sw - w end
    if l < 0 then l = 0 end
    if t > sh then t = sh end
    if t - h < 0 then t = h end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
  end
  mover:SetScript("OnUpdate", function()
    if not frame.moving then mover:Hide() return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stopMoving(frame) return end
    M.MoveTo(GetCursorPosition())
  end)
  frame:SetScript("OnDragStart", function(self)
    if self.moving or self.sizing then return end
    M.KeepOnScreen()
    local l, t = self:GetLeft(), self:GetTop()
    if not (l and t) then return end
    local cx, cy = GetCursorPosition()
    self.drag = { l = l, t = t, x = cx, y = cy }
    self.moving = true
    mover:Show()
  end)
  frame:SetScript("OnDragStop", stopMoving)
  frame:HookScript("OnMouseUp", stopMoving)
  frame:HookScript("OnHide", stopMoving)
  -- where the dungeon loot window stood before it became this one
  local pt = S().point or (type(EverlookDBSettings) == "table" and type(EverlookDBSettings.loot) == "table" and EverlookDBSettings.loot.point)
  if type(pt) == "table" and pt[1] then frame:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else frame:SetPoint("CENTER") end
  UI.WindowChrome(frame, T)
  UI.RegisterWindow(frame, { title = "EverlookDB", icon = "database", app = app })
  -- one of our windows: opening another of ours puts it in this one's place, with a back link (EverlookUI 22)
  if UI.FamilyWindow then UI.FamilyWindow(frame, { backLabel = "EverlookDB", noHost = true }) end
  -- the title bar (the same in every window of ours): EverlookDB and the page's line, the gear (settings) and close
  local bar = UI.TitleBar(frame, { title = "EverlookDB", icon = "database", onGear = function() app:Open() end,
    gearTip = "Settings", gearDesc = "Sharing game data, tooltips and more." })
  frame.title, frame.subtitle, frame.gear = bar.title, bar.sub, bar.gear

  M.BuildNav(frame)

  -- the pages' place, right of the left column
  frame.body = CreateFrame("Frame", nil, frame)
  frame.body.eluiTheme = T
  frame.body:SetPoint("TOPLEFT", 16 + M.NAV_W, -HEAD)
  frame.body:SetPoint("BOTTOMRIGHT", -16, FOOT)

  -- footer: sharing game data (click: its settings), and the page's own line on the right
  local sharing = CreateFrame("Button", nil, frame)
  sharing:SetHeight(20)
  sharing:SetPoint("BOTTOMLEFT", 12, 8)
  sharing.text = UI.Text(sharing, T.fontSmall, T.muted)
  sharing.text:SetPoint("LEFT", 6, 0)
  sharing:SetScript("OnClick", function() app:Open("status") end)
  sharing:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Sharing game data", 1, 1, 1)
    GameTooltip:AddLine("While you play, EverlookDB notes game facts (loot, vendors, quests, where NPCs stand) to fill in the site. Nothing about you. Click to see what you've added or turn it off.", 0.6, 0.62, 0.68, true)
    GameTooltip:Show()
  end)
  sharing:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.sharing = sharing
  frame.credit = UI.Text(frame, T.fontSmall, T.muted)
  frame.credit:SetPoint("BOTTOMRIGHT", -18, 13)
  frame.credit:SetJustifyH("RIGHT")

  -- resize from the bottom right corner (the same dots as in our other windows); the size is kept for every page
  frame:SetResizable(true)
  local sh = (UIParent and UIParent:GetHeight() or 1080) - 60
  local sw = (UIParent and UIParent:GetWidth() or 1920) - 60
  if frame.SetResizeBounds then frame:SetResizeBounds(MIN_W, math.min(MIN_H, sh), sw, sh)
  elseif frame.SetMinResize then frame:SetMinResize(MIN_W, math.min(MIN_H, sh)); if frame.SetMaxResize then frame:SetMaxResize(sw, sh) end end
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 60)
  for i = 0, 2 do
    for j = 0, i do
      local d = grip:CreateTexture(nil, "ARTWORK")
      d:SetColorTexture(T.muted[1], T.muted[2], T.muted[3], 0.5)
      d:SetSize(2, 2)
      d:SetPoint("BOTTOMRIGHT", -(2 + j * 4), 2 + (i - j) * 4)
    end
  end
  local function stopSizing()
    if not frame.sizing then return end
    frame:StopMovingOrSizing()
    frame.sizing = nil
    S().size = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
    local l, t = frame:GetLeft(), frame:GetTop()
    if l and t then
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
      local p, _, rp, x, y = frame:GetPoint()
      S().point = { p, rp, x, y }
    end
    if frame.fitLater then frame.fitLater = nil; applySize() end
    M.KeepOnScreen()
  end
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or frame.moving then return end
    frame.sizing = true
    frame:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", stopSizing)
  grip:SetScript("OnHide", stopSizing)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Drag to resize", 1, 1, 1)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.grip = grip

  frame:SetScript("OnShow", function() M.RefreshNav(); showPage(current or S().page) end)
  frame:SetScript("OnHide", function() GameTooltip:Hide() end)
  UI.CloseOnEscape(frame)
  frame.eluiEscape = function()
    local p = current and M.pages[current]
    if p and p.escape then return p.escape() end
  end
  frame:Hide()
end

function M.Frame() if not frame then build() end return frame end

-- Opens the window on page `id` (default: the last one shown).
function M.Open(id)
  if not frame then build() end
  if id then current = id end
  if frame:IsShown() then showPage(current or S().page) else frame:Show() end
end

function M.Toggle()
  if frame and frame:IsShown() then frame:Hide() else M.Open() end
end

function M.IsShown() return frame ~= nil and frame:IsShown() end
function M.Current() return current end

-- Key Bindings > AddOns > EverlookDB (Bindings.xml)
BINDING_HEADER_EVERLOOKDB = "EverlookDB"
BINDING_NAME_EVERLOOKDB_TOGGLE = "Open or close EverlookDB"
function EverlookDB_ToggleHome() M.Toggle() end
