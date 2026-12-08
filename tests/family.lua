-- The family check: one EverlookDB addon loaded next to EverlookDB, its page opened in /edb, and every tab, row, link
-- and the gold button clicked. Each click must put something visible in /edb's pane (drawn inside it) or in front
-- (a window of ours that took /edb's place), and nothing may report an error. Run by tests/family.py, one fresh game
-- per addon. Returns a list of problems (empty: all good) and a list of what each click showed.
local folder, ns = ...
local UI = LibStub("EverlookUI-1")
local problems, seen = {}, {}
local function bad(msg) problems[#problems + 1] = msg end

local errorsBefore = #MOCK.errors
local function newErrors(what)
	if #MOCK.errors > errorsBefore then
		for i = errorsBefore + 1, #MOCK.errors do bad(what .. ": error: " .. tostring(MOCK.errors[i])) end
		errorsBefore = #MOCK.errors
	end
end
newErrors("loading")

local M = ns and ns.Main
if not M then bad("EverlookDB's main window isn't reachable") return problems, seen end
if type(EverlookDBSettings) ~= "table" then EverlookDBSettings = {} end
-- opening the page must not click anything by itself (it once unlocked the chat and opened Copy chat): every row's
-- onClick is counted while the page opens, fresh (nothing remembered); only rows marked page = true may run
local ran, counting = {}, true
do
	local pg = UI.homePages and UI.homePages[folder] -- the registered page itself (HomePageOf hands out copies)
	local function wrap(rows)
		if type(rows) ~= "table" then return rows end
		for _, d in ipairs(rows) do
			if type(d) == "table" and type(d.onClick) == "function" and not d.familyWrapped and d.page ~= true then
				local fn, label = d.onClick, d.label
				d.familyWrapped = true
				d.onClick = function(...)
					if counting then ran[#ran + 1] = tostring(UI.HomeValue and UI.HomeValue(label) or label) end
					return fn(...)
				end
			end
		end
		return rows
	end
	if pg then
		if type(pg.rows) == "function" then
			local f = pg.rows
			pg.rows = function(...) return wrap(f(...)) end
		else
			wrap(pg.rows)
		end
	end
end
M.OpenAddon(folder)
pcall(MOCK.RunTimers)
local home = EverlookDBMainWindow
local view = M.View()
if not (home and home:IsShown() and view and view:IsVisible()) then
	bad(("the page didn't open in /edb (window %s, shown %s, view %s, visible %s)"):format(tostring(home ~= nil), tostring(home and home:IsShown()),
		tostring(view ~= nil), tostring(view and view:IsVisible())))
	for i = errorsBefore + 1, #MOCK.errors do bad(tostring(MOCK.errors[i])) end
	return problems, seen
end
newErrors("opening the page")
counting = false
for _, l in ipairs(ran) do bad("opening the page clicked \"" .. l .. "\" by itself") end

-- what's on screen of ours: the pane's hosted page or window, or a window in front
local function visibleIn(f)
	if not f or not f.IsVisible or not f:IsVisible() then return false end
	MOCK.ResetLayout()
	local l, b, r, t = MOCK.Rect(f)
	return l ~= nil and (r - l) >= 100 and (t - b) >= 60
end

local function hostedShows()
	local h = view.hosted
	if not h then return nil end
	if h.frame then
		if not visibleIn(h.frame) then return nil end
		if h.frame.titleBar and h.frame.titleBar:IsShown() then bad("hosted window " .. UI.WindowTitle(h.frame) .. " still shows its own title bar") end
		return "drawn inside: " .. UI.WindowTitle(h.frame)
	end
	if h.app then
		local s = h.app.sections[h.id]
		local holder = s and (s.hostHolder or s.holder)
		if holder and visibleIn(holder) then return "drawn inside: " .. h.app.name .. " / " .. tostring(s.title) end
	end
	return nil
end

local function frontShows(except)
	for w in pairs(UI.ShownWindows()) do
		if w ~= home and w:GetParent() == UIParent and not w.eluiHosted and visibleIn(w) and not except[w] then
			local info = UI.WindowInfo(w)
			if not (info and info.noTaskbar) then return w end
		end
	end
	return nil
end

-- clicks one thing on the page and says what came of it; then puts /edb back on this page
local function click(what, fn, mayJustAct)
	local before = UI.ShownWindows()
	local ok, err = pcall(fn)
	if not ok then bad(what .. ": " .. tostring(err)) end
	pcall(MOCK.RunTimers)
	newErrors(what)
	local result
	if home:IsShown() and view:IsVisible() then
		result = hostedShows()
	end
	if not result then
		local w = frontShows(before)
		if w then
			result = "in front: " .. UI.WindowTitle(w)
			if not w.titleBar then bad(what .. ": the window in front (" .. UI.WindowTitle(w) .. ") has no title bar") end
			if home:IsShown() then bad(what .. ": /edb stayed open behind " .. UI.WindowTitle(w) .. " (one window at a time)") end
		end
	end
	if not result and mayJustAct and home:IsShown() then result = "did its thing, page stays" end
	if not result then bad(what .. ": nothing visible appeared") end
	seen[#seen + 1] = what .. " -> " .. tostring(result)
	-- back to this page in /edb, the way a player would come back
	for w in pairs(UI.ShownWindows()) do
		if w ~= home and w:GetParent() == UIParent and not w.eluiHosted then pcall(w.Hide, w) end
	end
	if not home:IsShown() then home:Show() end
	M.OpenAddon(folder)
	pcall(MOCK.RunTimers)
	newErrors(what .. " (coming back)")
end

local page = UI.HomePageOf(folder)
if not page then bad("no home page") return problems, seen end

-- the tabs
for i = 1, #(view.tabDefs or {}) do
	local d = view.tabDefs[i]
	local tab = view.tabs[i]
	local label = tostring(UI.HomeValue(d.label) or i)
	click("tab " .. label, function() tab:GetScript("OnClick")(tab) end)
	if view.hosted and view.hosted.tab ~= i and not view.nohost[folder .. "\001" .. label] then
		-- it showed something else, or handed off: fine as long as something showed (checked above)
	end
end
-- the rows that aren't tabs (a list with no tabs: its rows) and the links top right (actions, Settings, Open)
view:Release()
view:Paint()
for i, r in ipairs(view.rows) do
	if r:IsShown() and r.fn then
		local label = r.label:GetText() or ("row " .. i)
		click("row " .. label, function() r:GetScript("OnClick")(r) end)
	end
end
local links = {}
for _, l in ipairs(view.links) do if l:IsShown() then links[#links + 1] = l:GetText() end end
for _, text in ipairs(links) do
	if text ~= "Hide this" then
		click("link " .. text, function()
			for _, l in ipairs(view.links) do
				if l:IsShown() and l:GetText() == text then l:GetScript("OnClick")(l) return end
			end
			error("the link is gone")
		end, true)
	end
end
-- the gold button (shown while nothing is drawn)
view:Release()
view.autoFor = folder
view:Paint()
if view.primary:IsShown() then
	local label = view.primary:GetText()
	click("gold button " .. tostring(label), function() view.primary:GetScript("OnClick")(view.primary) end, true)
end
newErrors("the end")
home:Hide()
return problems, seen
