-- EverlookDB: the main window (/edb). A shell with pages: today one, Dungeons (loot and quests, Loot.lua); later a
-- column on the left can list more pages (our other addons) without changing the pages themselves.
--   M.AddPage(id, { title, subtitle, icon, build = fn(body) -> page frame, show = fn(), footer = text })
--   M.Open(id) / M.Toggle() / M.IsShown()
-- The header has the title, a gear (the settings window) and close; the footer says whether game data is being
-- shared with EverlookDB (a click opens its page in the settings).
local ADDON, ns = ...
local UI = LibStub("EverlookUI-1")
local U = UI.Util
local app = ns.app
if not app then return end

local M = { pages = {}, order = {} }
ns.Main = M

local T = app.T or UI.MakeTheme({ 1.0, 0.824, 0.0 })
local W, H = 1000, 600
local HEAD, FOOT = 50, 34
M.NAV_W = 0 -- the left column for more pages, once there is one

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

local function showPage(id)
  local p = M.pages[id] or M.order[1]
  if not p then return end
  current = p.id
  S().page = p.id
  for _, q in ipairs(M.order) do
    if q.frame then q.frame:SetShown(q == p) end
  end
  if not p.frame then
    p.frame = p.build(frame.body)
    p.frame:SetAllPoints(frame.body)
  end
  p.frame:Show()
  frame.subtitle:SetText(p.subtitle or "")
  refreshFooter()
  if p.show then p.show() end
end

local function build()
  frame = CreateFrame("Frame", "EverlookDBMainWindow", UIParent)
  frame.eluiTheme = T
  frame:SetSize(W, H)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    S().point = { p, rp, x, y }
  end)
  -- where the dungeon loot window stood before it became this one
  local pt = S().point or (type(EverlookDBSettings) == "table" and type(EverlookDBSettings.loot) == "table" and EverlookDBSettings.loot.point)
  if type(pt) == "table" and pt[1] then frame:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else frame:SetPoint("CENTER") end
  UI.WindowChrome(frame, T)
  UI.RegisterWindow(frame, { title = "EverlookDB", icon = "database", app = app })
  UI.CloseButton(frame, T)

  local icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("TOPLEFT", 18, -18)
  if UI.SetIcon(icon, "database") then icon:SetVertexColor(rgba(T.accent)) end
  frame.title = UI.Text(frame, T.fontTitle, T.text)
  frame.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  frame.title:SetText("EverlookDB")
  frame.subtitle = UI.Text(frame, T.fontSmall, T.muted)
  frame.subtitle:SetPoint("LEFT", frame.title, "RIGHT", 12, -1)

  -- the gear: everything else (sharing game data, tooltips, quest item sparkles) is in the settings window
  local gear = CreateFrame("Button", nil, frame)
  gear:SetSize(24, 24)
  gear:SetPoint("TOPRIGHT", -40, -12)
  gear.icon = gear:CreateTexture(nil, "ARTWORK")
  gear.icon:SetSize(14, 14)
  gear.icon:SetPoint("CENTER")
  if UI.SetIcon(gear.icon, "gear") then gear.icon:SetVertexColor(rgba(T.muted)) end
  gear:SetScript("OnClick", function() app:Open() end)
  gear:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(rgba(T.text))
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Settings", 1, 1, 1)
    GameTooltip:AddLine("Sharing game data, tooltips and more.", 0.6, 0.62, 0.68, true)
    GameTooltip:Show()
  end)
  gear:SetScript("OnLeave", function(self) self.icon:SetVertexColor(rgba(T.muted)); GameTooltip:Hide() end)
  frame.gear = gear

  -- the pages' place (a left column for more pages would start at NAV_W)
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

  frame:SetScript("OnShow", function() showPage(current or S().page) end)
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
