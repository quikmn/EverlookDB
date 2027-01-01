-- Offline tests for EverlookDB Collector against wowmock.lua: settings live apart from the uploaded data
-- (and `paused` moves out of it), every slash command and the window; no names of players in the data.
local ROOT = ...
local ADDON = "EverlookDB"
local ns = {}
local failures, passes = {}, 0

local function step(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passes = passes + 1
		print("  ok   " .. name)
	else
		failures[#failures + 1] = name .. ": " .. tostring(err)
		print("  FAIL " .. name .. "\n         " .. tostring(err))
	end
end
local function check(cond, msg) if not cond then error(msg, 2) end end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function last() return MOCK.log[#MOCK.log] or "" end

-- Extra API the collector touches
time, date = os.time, os.date
GetBuildInfo = function() return "1.16.1", "12345" end
C_Map = { GetBestMapForUnit = function() return 1429 end, GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end }
C_NamePlate = { GetNamePlates = function() return {} end }
C_TooltipInfo = { GetUnit = function() return nil end }
GetInstanceInfo = function() return "Elwynn", "none" end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 30 end
CORPSE_TOOLTIP = "Corpse of %s"
UNITNAME_TITLE_COMPANION, UNITNAME_TITLE_PET = "%s's Companion", "%s's Pet"
MOCK.reloads = 0
C_UI = { Reload = function() MOCK.reloads = MOCK.reloads + 1 end }
LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %s.", "You receive item: %sx%d."
CURRENCY_GAINED, CURRENCY_GAINED_MULTIPLE = "You receive currency: %s.", "You receive currency: %s x%d."
CURRENCY_GAINED_MULTIPLE_BONUS = "You receive currency: %s x%d. (Bonus Objective)"
COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
LOOT_ITEM_CREATED_SELF, LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %s.", "You create: %sx%d."
-- bags, mail and buying, which the collector watches through hooks (defined before it loads, as in the game)
MOCK.bag, MOCK.mail, MOCK.targeting = {}, {}, false
C_Container = {
	GetContainerItemID = function(_, slot) return MOCK.bag[slot] and MOCK.bag[slot].id end,
	GetContainerItemInfo = function(_, slot)
		local b = MOCK.bag[slot]
		return b and { hasLoot = b.loot, isLocked = b.locked, stackCount = b.n, itemID = MOCK.bagIDs and b.id or nil }
	end,
	-- bag 0 only; MOCK.bagSlots 0 (the default) keeps the bags unreadable, as before
	GetContainerNumSlots = function(bag) return bag == 0 and (MOCK.bagSlots or 0) or 0 end,
	UseContainerItem = function() end,
	PickupContainerItem = function() end,
}
SpellIsTargeting = function() return MOCK.targeting end
BuyMerchantItem = function() end
GetInboxHeaderInfo = function(i)
	local m = MOCK.mail[i]
	if m then return nil, nil, "Someone", "Subject", 0, 0, 3, true, false, false, true, m.canReply, false end
end
GetInboxInvoiceInfo = function(i) return MOCK.mail[i] and MOCK.mail[i].invoice end
GetInboxItemLink = function(i, a) local m = MOCK.mail[i]; return m and m.items[a] end
TakeInboxItem = function() end
AutoLootMailItem = function() end

local globalWrites = {}
local addonEnv = setmetatable({}, { __index = _G, __newindex = function(_, k, v) globalWrites[k] = true; _G[k] = v end })

step("load TOC files", function()
	-- data saved by an older version: paused inside the uploaded data, and a pending save confirmation
	EverlookDBData = { format = 1, locale = "enUS", since = 1700000000, paused = true, savingAt = os.time(),
		npc = { [1] = { name = "Kobold" } }, loot = { ["u:1"] = { n = 3, i = {} } }, obj = {}, vendor = {}, quest = {}, trainer = {} }
	EverlookDBSettings = nil
	local toc = assert(io.open(ROOT .. "/" .. ADDON .. ".toc")):read("*a")
	for line in toc:gmatch("[^\r\n]+") do
		if not line:match("^%s*#") and line:match("%.lua%s*$") then
			local chunk, err = loadfile(ROOT .. "/" .. line:gsub("\\", "/"):gsub("%s+$", ""))
			if not chunk then error("syntax: " .. err) end
			setfenv(chunk, addonEnv)
			chunk(ADDON, ns)
		end
	end
	SlashCmdList.EVERLOOKDB("") -- before login: nothing yet, and no error
end)

step("login: settings get their defaults; paused and the save stamp move out of the data", function()
	local realPrint = print
	print = function(s) MOCK.log[#MOCK.log + 1] = s end
	MOCK.Fire("PLAYER_LOGIN")
	MOCK.RunTimers()
	print = realPrint
	local s = EverlookDBSettings
	check(type(s) == "table", "no settings table")
	check(s.saveReminder == nil and s.savedMessage == true, "defaults")
	check(s.paused == true and ns.IsPaused(), "paused not carried over")
	check(EverlookDBData.paused == nil and EverlookDBData.savingAt == nil, "settings left in the uploaded data")
	check(s.lastSave ~= nil and last():find("data saved", 1, true), "save confirmation: " .. last())
	check(EverlookDBData.npc[1].name == "Kobold", "data lost")
	-- the file gets a random name once, so a copy of it in another account (the same since) counts on its own
	local fid = EverlookDBData.fid
	check(type(fid) == "string" and #fid == 16 and fid:match("^%x+$"), "file name: " .. tostring(fid))
	check(ns.Care.NewFileId() ~= fid, "file names are random")
	local d = { since = 1700000000, fid = "not hex!", npc = {}, loot = {}, obj = {}, vendor = {}, quest = {}, trainer = {} }
	ns.Care.Repair(d)
	check(d.fid == nil and d.since == 1700000000, "a bad file name is dropped, to be made again")
end)

step("pause, resume and status from chat", function()
	SlashCmdList.EVERLOOKDB("resume")
	check(not ns.IsPaused() and EverlookDBSettings.paused == false and last():find("sharing game data: on", 1, true), "resume")
	SlashCmdList.EVERLOOKDB("pause")
	check(ns.IsPaused() and EverlookDBSettings.paused == true and EverlookDBData.paused == nil, "pause")
	SlashCmdList.EVERLOOKDB("resume")
	MOCK.log = {}
	SlashCmdList.EVERLOOKDB("status")
	check(MOCK.log[1]:find("v0.1.0-test", 1, true) and MOCK.log[1]:find("Sharing game data:", 1, true), "status header: " .. tostring(MOCK.log[1]))
	check(MOCK.log[2]:find("1 NPCs, 1 loot sources %(3 looted%)") and MOCK.log[#MOCK.log]:find("SavedVariables", 1, true), "status: " .. table.concat(MOCK.log, " / "))
end)

step("chat commands follow the shared pattern: on/off, get/set, aliases, suggestions", function()
	check(SLASH_EVERLOOKDB1 == "/edb" and SLASH_EVERLOOKDB2 == "/everlookdb", "slash words")
	SlashCmdList.EVERLOOKDB("off")
	check(ns.IsPaused() and last():find("Sharing game data: off", 1, true), "off: " .. last())
	SlashCmdList.EVERLOOKDB("on")
	check(not ns.IsPaused() and last():find("Sharing game data: on", 1, true), "on: " .. last())
	SlashCmdList.EVERLOOKDB("toggle")
	check(ns.IsPaused(), "toggle")
	SlashCmdList.EVERLOOKDB("resume")
	check(not ns.IsPaused(), "resume after toggle")
	SlashCmdList.EVERLOOKDB("set savedmessage off")
	check(EverlookDBSettings.savedMessage == false, "set")
	SlashCmdList.EVERLOOKDB("get savedmessage")
	check(last():find(": off", 1, true), "get: " .. last())
	SlashCmdList.EVERLOOKDB("savedmessage on")
	SlashCmdList.EVERLOOKDB("sav")
	check(last():find("Did you mean /edb save", 1, true) or last():find("Did you mean /edb savedmessage", 1, true), "suggestion: " .. last())
	SlashCmdList.EVERLOOKDB("stats")
	check(last():find("Did you mean /edb status?", 1, true), "typo suggestion: " .. last())
	SlashCmdList.EVERLOOKDB("version")
	check(last():find("v0.1.0-test", 1, true), "version: " .. last())
	SlashCmdList.EVERLOOKDB("reset")
	check(last():find("nothing to reset", 1, true), "reset: " .. last())
end)

step("settings from chat, with checks", function()
	SlashCmdList.EVERLOOKDB("savedmessage off")
	check(EverlookDBSettings.savedMessage == false, "savedmessage")
	SlashCmdList.EVERLOOKDB("savedmessage on")
	SlashCmdList.EVERLOOKDB("settings")
	SlashCmdList.EVERLOOKDB("bogus")
	check(last():find("/edb help", 1, true), "unknown")
	MOCK.log = {}
	SlashCmdList.EVERLOOKDB("help")
	local s = table.concat(MOCK.log, "\n")
	for _, c in ipairs({ "save", "on || off || toggle", "status", "feedback", "get [setting]", "search <words>" }) do check(s:find("/edb " .. c, 1, true), "help lacks " .. c) end
	check(s:find("Also works as /everlookdb", 1, true), "help lacks the alias")
end)

step("save reloads and stamps the settings, not the data", function()
	SlashCmdList.EVERLOOKDB("save")
	check(MOCK.reloads == 1, "no reload")
	check(EverlookDBSettings.savingAt and EverlookDBData.savingAt == nil, "save stamp in the data")
end)

step("feedback opens our own link window, not a Blizzard popup", function()
	SlashCmdList.EVERLOOKDB("feedback")
	check(EverlookDBFeedbackWindow and EverlookDBFeedbackWindow:IsShown(), "feedback window")
	check(EverlookDBFeedbackWindow.box:GetText():find("github.com/quikmn/EverlookDB", 1, true), "feedback url")
	EverlookDBFeedbackWindow:Hide()
	SlashCmdList.EVERLOOKDB("bug")
	check(EverlookDBFeedbackWindow:IsShown(), "bug alias")
	EverlookDBFeedbackWindow:Hide()
	check(next(StaticPopupDialogs) == nil, "StaticPopupDialogs used")
end)

step("bare /edb opens the main EverlookDB window (dungeons); the gear and the sharing line open the settings", function()
	if EverlookDBOptionsWindow then EverlookDBOptionsWindow:Hide() end
	SlashCmdList.EVERLOOKDB("")
	local m = EverlookDBMainWindow
	check(m and m:IsShown() and ns.Main.Current() == "dungeons", "bare /edb didn't open the main window")
	check(m.title:GetText() == "EverlookDB", "title: " .. tostring(m.title:GetText()))
	check(not (EverlookDBOptionsWindow and EverlookDBOptionsWindow:IsShown()), "bare /edb opened the settings window")
	check(m.sharing.text:GetText():find("Sharing game data with EverlookDB: on", 1, true), "sharing line: " .. tostring(m.sharing.text:GetText()))
	m.gear:GetScript("OnClick")(m.gear)
	local f = EverlookDBOptionsWindow
	check(f and f:IsShown() and f.navButtons and f.navButtons.privacy, "the gear didn't open the settings")
	-- one window at a time: the settings take the home's place, with a back link
	check(not m:IsShown() and f.eluiCameFrom == m, "the settings took the home's place")
	check(f.eluiBack and f.eluiBack:IsShown(), "a back link in the settings")
	f:Hide()
	check(not m:IsShown(), "closing the settings doesn't bring the home back")
	SlashCmdList.EVERLOOKDB("")
	check(m:IsShown(), "/edb again")
	m.sharing:GetScript("OnClick")(m.sharing)
	check(f:IsShown() and not m:IsShown(), "the sharing line didn't open the settings")
	f.eluiBack:GetScript("OnClick")(f.eluiBack)
	check(m:IsShown() and not f:IsShown(), "Back: the home again")
	SlashCmdList.EVERLOOKDB("")
	check(not m:IsShown(), "bare /edb doesn't close it again")
	SlashCmdList.EVERLOOKDB("settings")
	check(f:IsShown() and not m:IsShown(), "/edb settings")
	f:Hide()
end)

step("the home: Dungeons, your addons with their pages, more from us folded; hide, turn on, key binding", function()
	local UI = LibStub("EverlookUI-1")
	local saved = C_AddOns
	local world = { EverlookDB = "loaded", EverlookDBAuctions = "loaded", Whack = "loaded", EverlookPets = "off" }
	C_AddOns = {
		GetAddOnMetadata = saved.GetAddOnMetadata,
		IsAddOnLoaded = function(n) return world[n] == "loaded" end,
		DoesAddOnExist = function(n) return world[n] ~= nil end,
		GetAddOnInfo = function(n) if not world[n] then return n, nil, nil, false, "MISSING" end return n, n, "", true, nil end,
		GetAddOnEnableState = function(n) return world[n] == "off" and 0 or 2 end,
		EnableAddOn = function(n) if world[n] == "off" then world[n] = "on" end end,
	}
	local opened
	UI.RegisterHomePage({
		addon = "EverlookDBAuctions", badge = function() return "2d" end,
		status = function() return "Alliance: 812 prices, 2 days old" end,
		rows = { { label = "Gold and income", onClick = function() opened = "gold" end } },
		primary = { label = "Search prices", onClick = function() opened = "search" end },
	})
	local M = ns.Main
	M.Open("dungeons")
	local m = EverlookDBMainWindow
	local function rows()
		local out = {}
		for _, b in ipairs(m.nav.rows) do if b:IsShown() then out[#out + 1] = b end end
		return out
	end
	local function labels()
		local t = {}
		for _, b in ipairs(rows()) do t[#t + 1] = b.text:GetText() .. (b.badge:GetText() ~= "" and ("[" .. b.badge:GetText() .. "]") or "") end
		return table.concat(t, ",")
	end
	local yours, more = M.Lists()
	for _, it in ipairs(yours) do check(it.folder ~= "EverlookDB", "the home doesn't list itself") end
	check(#more > 0, "something to offer")
	local first = labels()
	check(first:find("^Dungeons,Auctions%[2d%],Whack,More from us %(%d+%)$") ~= nil, "nav: " .. first)
	check(rows()[1].active, "Dungeons is lit")
	eq(m:GetWidth(), 1050, "Dungeons: the one window size (it never jumps between pages)")
	-- an addon's page: one click
	rows()[2]:GetScript("OnClick")(rows()[2])
	eq(M.Current(), "addon", "the addon page")
	local view = M.View()
	eq(view.title:GetText(), "Auctions", "its page")
	eq(view.status:GetText(), "Alliance: 812 prices, 2 days old", "status line")
	check(rows()[2].active and not rows()[1].active, "its row is lit")
	eq(m:GetWidth(), 1050, "an addon's page: the same width as Dungeons")
	-- the corner grip: the size you leave it at is kept, on every page
	check(m.grip ~= nil, "a resize grip in the corner")
	m.grip:GetScript("OnMouseDown")(m.grip, "LeftButton")
	m:SetSize(1200, 700)
	m.grip:GetScript("OnMouseUp")(m.grip)
	rows()[1]:GetScript("OnClick")(rows()[1])
	eq(m:GetWidth(), 1200, "Dungeons keeps the size you gave it")
	rows()[2]:GetScript("OnClick")(rows()[2])
	eq(m:GetWidth(), 1200, "and so does the addon page")
	EverlookDBSettings.main.size = nil
	-- a short screen (a 1080p game window without a UI scale is 768 tall): the window always leaves room to move it,
	-- even when a page asks for more height than that
	local oldH = UIParent.__h
	UIParent.__h = 768
	M.fitW, M.fitH = 700, 900
	M.ApplySize()
	check(m:GetHeight() <= 708, "the window keeps 60 free on a 768 tall screen: " .. tostring(m:GetHeight()))
	UIParent.__h = oldH
	M.fitW, M.fitH = nil, nil
	-- moving is our own: the game never clamps or snaps the window; it follows the mouse and stays on the screen
	M.ApplySize()
	check(not m:IsClampedToScreen(), "the game's clamping is off (it snapped the window)")
	local got
	local origSet = m.SetPoint
	m.SetPoint = function(self, p, rel, rp, x, y) got = { p = p, x = x, y = y }; return origSet(self, p, rel, rp, x, y) end
	m:SetSize(1050, 400)
	local dl, dt = m:GetLeft(), m:GetTop()   -- the mock's window: 100, 500
	m:GetScript("OnDragStart")(m)
	check(m.moving, "a drag starts a move")
	local cx, cy = GetCursorPosition()
	M.MoveTo(cx + 50, cy - 40)
	check(got and got.p == "TOPLEFT" and math.abs(got.x - (dl + 50)) < 1 and math.abs(got.y - (dt - 40)) < 1,
		"the window follows the mouse by the same amount: " .. tostring(got and got.x) .. "," .. tostring(got and got.y))
	M.MoveTo(cx + 5000, cy + 5000)
	check(got.x + m:GetWidth() <= UIParent:GetWidth() + 0.5 and got.y <= UIParent:GetHeight() + 0.5,
		"pulled off the top right: it stops at the screen's edge")
	M.MoveTo(cx - 5000, cy - 5000)
	check(got.x >= -0.5 and got.y - m:GetHeight() >= -0.5, "pulled off the bottom left: it stops at the edge")
	-- while it moves nothing else places it: a page change's fit waits, a SetPoint from elsewhere is held back and noted
	local placed = got
	UI.ClearMoveLog()
	M.fitW, M.fitH = 700, 300
	M.ApplySize()
	check(m.fitLater, "a fit while it moves waits until you let go")
	m:ClearAllPoints()
	m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	check(got == placed, "a SetPoint from elsewhere doesn't reach the window while it moves")
	local log = UI.MoveLog()
	check(log == EverlookDBSettings.moveLog, "the move log is kept in the settings")
	check(#log == 2 and log[2].what == "held back while moving" and log[2].win == "EverlookDB (/edb)"
		and tostring(log[2].ctx):find("page ", 1, true) and log[2].detail:find("SetPoint CENTER", 1, true), "and it is noted, with the page shown")
	M.fitW, M.fitH = nil, nil
	m.StartMoving = function() error("the game's mover must not be used") end
	m.StartSizing = function() error("the game's sizer must not be used") end
	m:GetScript("OnDragStop")(m)
	check(not m.moving and not m.fitLater and type(EverlookDBSettings.main.point) == "table",
		"letting go ends the move, does the fit that waited and keeps the place")
	check(got.p == "TOPLEFT", "and it is held by its top left corner")
	m.SetPoint = origSet
	-- the title bar moves it the same way
	m.titleBar:GetScript("OnDragStart")(m.titleBar)
	check(m.moving and UI.IsMoving(m) == "move", "the title bar starts the same move")
	m.titleBar:GetScript("OnDragStop")(m.titleBar)
	check(not m.moving and not UI.IsMoving(), "and ends it")
	-- resizing is our own too: the corner follows the mouse, never past the screen less 60, and the size is kept
	m.grip:GetScript("OnMouseDown")(m.grip, "LeftButton")
	check(m.sizing and UI.IsMoving(m) == "size", "the grip starts a resize")
	local w0, h0 = m:GetWidth(), m:GetHeight()
	UI.SizeTo(cx + 40, cy + 30)
	check(math.abs(m:GetWidth() - (w0 + 40)) < 1 and math.abs(m:GetHeight() - (h0 - 30)) < 1,
		"its corner follows the mouse: " .. m:GetWidth() .. "x" .. m:GetHeight())
	UI.SizeTo(cx + 9000, cy - 9000)
	check(m:GetWidth() <= UIParent:GetWidth() - 60 and m:GetHeight() <= UIParent:GetHeight() - 60, "never as big as the screen")
	UI.SizeTo(cx - 9000, cy + 9000)
	check(m:GetWidth() >= 1050 and m:GetHeight() >= 560, "never smaller than its least size")
	m.grip:GetScript("OnMouseUp")(m.grip)
	check(not m.sizing and not UI.IsMoving(), "letting go ends it")
	check(EverlookDBSettings.main.size[1] == 1050 and EverlookDBSettings.main.size[2] == 560, "and the size is kept")
	EverlookDBSettings.main.size = nil
	m.StartMoving, m.StartSizing = nil, nil
	-- /edb debug moves prints what was noted
	local before = #MOCK.log
	SlashCmdList.EVERLOOKDB("debug moves")
	local said = table.concat(MOCK.log, " / ", before + 1)
	check(said:find("EverlookDB (/edb)", 1, true) and said:find("held back while moving", 1, true), "/edb debug moves: " .. said)
	SlashCmdList.EVERLOOKDB("debug moves clear")
	check(#UI.MoveLog() == 0, "/edb debug moves clear")
	M.ApplySize()
	rows()[1]:GetScript("OnClick")(rows()[1])
	rows()[2]:GetScript("OnClick")(rows()[2])
	view.rows[1]:GetScript("OnClick")(view.rows[1])
	eq(opened, "gold", "a row opens the addon's page")
	-- Whack registered nothing: a page made from its slash
	rows()[3]:GetScript("OnClick")(rows()[3])
	eq(view.primary:GetText(), "Open Whack", "a made page opens the addon")
	-- more from us: folded, then open; the off one says so and turns on
	local moreRow = rows()[4]
	moreRow:GetScript("OnClick")(moreRow)
	local open = labels()
	check(open:find("Pets[off]", 1, true) and open:find("Crafting", 1, true), "more, unfolded: " .. open)
	check(not open:find("Camping", 1, true) and not open:find("Quests", 1, true), "private addons are never offered")
	check(not open:find("Disenchant", 1, true) and not open:find("Colors", 1, true), "retired addons are never offered")
	for _, b in ipairs(rows()) do
		if b.key == "EverlookPets" then b:GetScript("OnClick")(b) end
	end
	eq(view.primary:GetText(), "Turn on", "Turn on")
	view.primary:GetScript("OnClick")(view.primary)
	eq(world.EverlookPets, "on", "EnableAddOn")
	eq(view.primary:GetText(), "Reload now", "then Reload now")
	-- hide a missing one: gone from the list, back to Dungeons
	for _, b in ipairs(rows()) do
		if b.key == "EverlookDBCrafting" then b:GetScript("OnClick")(b) end
	end
	check(not view.primary:IsShown(), "no gold button for a missing addon")
	view.links[1]:GetScript("OnClick")(view.links[1])
	check(not labels():find("Crafting", 1, true), "hidden: " .. labels())
	eq(M.Current(), "dungeons", "back on Dungeons")
	check(EverlookDBSettings.main.hidden.EverlookDBCrafting, "remembered")
	-- never for good: "Show hidden (1)" under More from us puts it back
	local undo
	for _, b in ipairs(rows()) do if b.text:GetText() == "Show hidden (1)" then undo = b end end
	check(undo, "a row to show hidden addons again: " .. labels())
	undo:GetScript("OnClick")(undo)
	check(labels():find("Crafting", 1, true), "it is listed again: " .. labels())
	check(not labels():find("Show hidden", 1, true), "and the row is gone: " .. labels())
	check(next(EverlookDBSettings.main.hidden) == nil, "nothing hidden any more")
	-- a tab drawn in an addon's page: a click on the addon in the list goes back to its list
	local happ = UI:NewApp({ name = "Hostage Test", addon = "HostageTest", settingsPanel = false })
	happ:Section("a", "A", function(stack) UI.Note(stack, "a") end)
	happ:Section("b", "B", function(stack) UI.Note(stack, "b") end)
	UI.RegisterHomePage({ addon = "EverlookDBAuctions", status = function() return "x" end,
		rows = { { label = "Page A", onClick = function() happ:Open("a") end }, { label = "Gold and income", onClick = function() opened = "gold" end } },
		primary = { label = "Search prices", onClick = function() opened = "search" end } })
	M.OpenAddon("EverlookDBAuctions")
	check(view.hosted == nil and view.rows[1]:IsShown(), "the addon's list")
	view.tabs[1]:GetScript("OnClick")(view.tabs[1])
	check(view.hosted and view.hosted.app == happ, "a tab is drawn in the page")
	eq(EverlookDBSettings.main.tabs.EverlookDBAuctions, "Page A", "the tab is remembered")
	local arow
	for _, b in ipairs(rows()) do if b.key == "EverlookDBAuctions" then arow = b end end
	arow:GetScript("OnClick")(arow)
	check(view.hosted == nil and view.rows[1]:IsShown() and view.primary:IsShown(), "the addon's row: back to its list")
	eq(M.Current(), "addon", "still on the addon's page")
	eq(EverlookDBSettings.main.tabs.EverlookDBAuctions, nil, "the list is what opens next time")
	arow:GetScript("OnClick")(arow)
	check(view.hosted == nil and view.rows[1]:IsShown(), "another click changes nothing")
	-- the Overview link does the same
	view.tabs[1]:GetScript("OnClick")(view.tabs[1])
	local over
	for _, l in ipairs(view.links) do if l:IsShown() and l:GetText() == "Overview" then over = l end end
	check(over, "a drawn tab has an Overview link")
	over:GetScript("OnClick")(over)
	check(view.hosted == nil and view.primary:IsShown(), "Overview: the list and the gold button")
	-- Escape on the home: the drawn page's own step first (an addon's picker, filter, edit), then it closes
	view.tabs[1]:GetScript("OnClick")(view.tabs[1])
	local pickerOpen = true
	happ.sections.a.escape = function() if pickerOpen then pickerOpen = false return true end end
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown() and pickerOpen == false and view.hosted, "Escape: the page's own step, /edb stays")
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(not m:IsShown(), "Escape closes the home")
	view:Release() -- (this mock doesn't run OnHide for what's inside a window that closes; the game does)
	check(happ.hostIn == nil, "the page went back to its app")
	for i = #UI.apps, 1, -1 do if UI.apps[i] == happ then table.remove(UI.apps, i) end end
	EverlookDBSettings.main.tabs = nil
	M.Open("dungeons")
	-- the window opens on the last page
	M.OpenAddon("EverlookDBAuctions")
	m:Hide()
	SlashCmdList.EVERLOOKDB("")
	eq(M.Current(), "addon", "reopens on the page used last")
	-- key binding
	EverlookDB_ToggleHome()
	check(not m:IsShown(), "the binding closes it")
	EverlookDB_ToggleHome()
	check(m:IsShown(), "and opens it")
	local xml = assert(io.open(ROOT .. "/Bindings.xml")):read("*a")
	check(xml:find("EVERLOOKDB_TOGGLE", 1, true) and xml:find("EverlookDB_ToggleHome()", 1, true), "Bindings.xml")
	check(BINDING_NAME_EVERLOOKDB_TOGGLE ~= nil, "binding name")
	m:Hide()
	EverlookDBSettings.main.page, EverlookDBSettings.main.folder, EverlookDBSettings.main.hidden = "dungeons", nil, nil
	UI.homePages.EverlookDBAuctions = nil
	C_AddOns = saved
end)

step("EverlookDB Quests' dungeon quests open here: the dungeon asked for, on its Quests", function()
	local UI = LibStub("EverlookUI-1")
	local inst = ns.LootData.instances[3]
	check(UI.OpenHomeDungeon("the " .. inst.name:gsub("^The ", ""), "quests"), "the home takes it")
	local m = EverlookDBMainWindow
	check(m:IsShown() and ns.Main.Current() == "dungeons", "on Dungeons")
	eq(EverlookDBSettings.loot.instance, inst.id, "the dungeon asked for")
	eq(EverlookDBSettings.loot.tab, "quests", "its Quests")
	check(UI.OpenHomeDungeon("Deadmines", "map") and EverlookDBSettings.loot.tab == "map", "or another tab")
	check(UI.OpenHomeDungeon("Deadmines") and EverlookDBSettings.loot.tab == "loot", "no tab named: its loot")
	eq(UI.home.dungeonOf(166), "Deadmines", "the dungeon a quest is for")
	eq(UI.home.dungeonOf(135), "Deadmines", "a step on the way to it too")
	eq(UI.home.dungeonOf(7), nil, "nil for a quest that is for none")
	check(UI.HomeDungeonsShown(), "Quests can tell the page is open")
	check(UI.OpenHomeDungeon(nil, "quests"), "no name: the one shown")
	check(UI.OpenHomeDungeon("no such place", "quests"), "an unknown name still opens Dungeons")
	m:Hide()
end)

step("settings window: every section builds; the sharing switch; Escape closes", function()
	ns.app:Open()
	local f = EverlookDBOptionsWindow
	for _, id in ipairs({ "status", "records", "privacy", "options", "status" }) do ns.app:Open(id) end
	check(not ns.app.sections.loot, "the old Dungeon loot section is still there")
	SlashCmdList.EVERLOOKDB("set sharing off")
	check(ns.IsPaused() and last():find("Share game data with EverlookDB: off", 1, true), "switch off: " .. last())
	SlashCmdList.EVERLOOKDB("set sharing on")
	check(not ns.IsPaused(), "switch on")
	f:GetScript("OnKeyDown")(f, "ESCAPE")
	check(not f:IsShown(), "escape")
end)

step("player-facing text never says record, pause, resume or stream", function()
	local words = { "record", "paus", "resum", "stream" }
	local function clean(where, t)
		if type(t) ~= "string" then return end
		local l = t:lower()
		for _, w in ipairs(words) do check(not l:find(w, 1, true), where .. " says '" .. w .. "': " .. t) end
	end
	MOCK.log = {}
	SlashCmdList.EVERLOOKDB("help")
	SlashCmdList.EVERLOOKDB("status")
	SlashCmdList.EVERLOOKDB("off")
	SlashCmdList.EVERLOOKDB("on")
	SlashCmdList.EVERLOOKDB("pause")
	SlashCmdList.EVERLOOKDB("resume")
	check(not ns.IsPaused(), "the hidden pause/resume aliases don't work")
	for _, l in ipairs(MOCK.log) do clean("chat", l) end
	for _, l in ipairs(ns.Problems()) do clean("status", l) end
	-- every text on every settings page, and the main window's header and footer
	for _, id in ipairs({ "status", "records", "privacy", "options" }) do
		ns.app:Open(id)
		for _, w in ipairs(ns.app.sections[id].stack.widgets) do
			for _, k in ipairs({ "text", "label", "title", "desc", "value" }) do
				local fs = w[k]
				if type(fs) == "table" and fs.GetText then clean("settings " .. id, fs:GetText()) end
			end
			if w.buttons then for _, b in ipairs(w.buttons) do clean("button", b:GetText()) end end
		end
	end
	EverlookDBOptionsWindow:Hide()
	ns.Main.Open()
	local m = EverlookDBMainWindow
	for _, fs in ipairs({ m.title, m.subtitle, m.sharing.text, m.credit }) do clean("main window", fs:GetText()) end
	m:Hide()
	local toc = assert(io.open(ROOT .. "/" .. ADDON .. ".toc")):read("*a")
	for line in toc:gmatch("[^\r\n]+") do if line:find("^## Title") or line:find("^## Notes") then clean("toc", line) end end
end)

step("status page: Lately shows whole place lines (wrapped notes, never cut off in a value column)", function()
	local t = time()
	local saved = EverlookDBSettings.recent
	EverlookDBSettings.recent = { { k = "zElwynn Forest", name = "Elwynn Forest", from = t - 60, to = t,
		c = { loot = 3, items = 5, kills = 4, quests = 2, handins = 1, vendors = 1 }, ids = {}, nids = 0 } }
	ns.app:Open("status")
	ns.app:Refresh()
	local line = ns.RecentLines()[1]
	check(line and #line > 60, "a long place line: " .. tostring(line))
	local found
	for _, w in ipairs(ns.app.sections.status.stack.widgets) do
		if w.text and w.text:GetText() == line then found = w end
		check(not (w.value and w.value:GetText() == line), "a place line sits in a one-line value column")
	end
	check(found, "no wrapped note holds the place line")
	EverlookDBSettings.recent = saved
	ns.app:Close()
end)

step("privacy: the data file holds no settings and no window position", function()
	ns.app:Open()
	EverlookDBOptionsWindow:GetScript("OnDragStart")(EverlookDBOptionsWindow)
	EverlookDBOptionsWindow:GetScript("OnDragStop")(EverlookDBOptionsWindow)
	check(EverlookDBSettings.window, "window position not saved")
	check(EverlookDBData.moveLog == nil and type(EverlookDBSettings.moveLog) == "table", "the move log is kept with the settings, not the data")
	for _, k in ipairs({ "window", "paused", "saveReminder", "reminderMinutes", "savingAt", "lastSave" }) do
		check(EverlookDBData[k] == nil, "data file holds " .. k)
	end
	ns.app:Close()
end)

step("no taint: only our own globals", function()
	local allowed = { EverlookDBData = true, EverlookDBSettings = true, SLASH_EVERLOOKDB1 = true, SLASH_EVERLOOKDB2 = true, LibStub = true,
		BINDING_HEADER_EVERLOOKDB = true, BINDING_NAME_EVERLOOKDB_TOGGLE = true, EverlookDB_ToggleHome = true }
	for k in pairs(globalWrites) do check(allowed[k], "addon assigned the global " .. tostring(k)) end
	check(next(UISpecialFrames) == nil, "UISpecialFrames used")
end)

step("status totals are counted once per frame and fresh on the next", function()
	local a = ns.Status()
	check(ns.Status() == a, "counted again in the same frame")
	local npcs = a.npcs
	EverlookDBData.npc[987654] = EverlookDBData.npc[987654] or { n = "Test" }
	MOCK.time = MOCK.time + 1
	local b = ns.Status()
	check(b ~= a and b.npcs == npcs + 1, "next frame not recounted")
	EverlookDBData.npc[987654] = nil
end)

step("quest turn-in: the NPC that takes it and where, never the player", function()
	local realGUID = UnitGUID
	UnitGUID = function(u) if u == "npc" then return "Creature-0-1-2-3-1077-0000ABCD" end return realGUID(u) end
	UnitLevel = UnitLevel or function() return 30 end
	GetQuestID = function() return 95810 end
	GetTitleText = function() return "Lost Relic Carry" end
	GetNumQuestRewards, GetNumQuestChoices, GetRewardMoney = function() return 0 end, function() return 0 end, function() return 0 end
	MOCK.Fire("QUEST_COMPLETE")
	MOCK.Fire("QUEST_TURNED_IN", 95810, 1250, 0)
	UnitGUID = realGUID
	local q = EverlookDBData.quest[95810]
	check(q and q.to == "u:1077", "turn-in NPC not recorded: " .. tostring(q and q.to))
	check(q.toAt == "1429:500:500", "turn-in spot: " .. tostring(q.toAt))
	check(q.done == 1 and q.xp and q.xp[30] == 1250, "turn-in or its XP not counted")
	local me = MOCK.units.player.name
	for k, v in pairs(q) do
		check(type(v) ~= "string" or not (me and v:find(me, 1, true)), "player name stored in " .. k)
	end
end)

step("quest turn-in: XP and money the game hides are skipped, not compared", function()
	MOCK.Fire("QUEST_TURNED_IN", 95812, MOCK.Secret(900), MOCK.Secret(50))
	local q = EverlookDBData.quest[95812]
	check(q and q.done == 1 and q.xp == nil and q.money == nil, "hidden values saved or turn-in lost")
end)

local FAVOR = "|cffffffff|Hcurrency:3402:0|h[Merchant's Favor]|h|r"
local function itemLink(id) return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[Thing]|h|r" end
local function crateWindow(qid)
	local realGUID = UnitGUID
	UnitGUID = function(u) if u == "npc" then return "Creature-0-1-2-3-256390-0000ABCD" end return realGUID(u) end
	GetQuestID = function() return qid end
	GetTitleText = function() return "A Sealed Crate" end
	MOCK.Fire("QUEST_COMPLETE")
	UnitGUID = realGUID
end

step("reward window: listed currencies, and reward items whose link is still loading (by the item id)", function()
	GetNumQuestRewards, GetNumQuestChoices, GetRewardMoney = function() return 1 end, function() return 0 end, function() return 750 end
	GetQuestItemLink = function() return nil end
	GetQuestItemInfo = function(kind, i) if kind == "reward" and i == 1 then return "Bag", 1, 2, 1, true, 248800 end end
	GetNumRewardCurrencies = function() return 1 end
	C_QuestOffer = { GetQuestRewardCurrencyInfo = function(kind, i)
		if kind == "reward" and i == 1 then return { currencyID = 3402, totalRewardAmount = 10, baseRewardAmount = 10 } end
	end }
	crateWindow(91901)
	local q = EverlookDBData.quest[91901]
	check(q.currency == "3402x10", "listed currency: " .. tostring(q.currency))
	check(q.reward == "248800x2" and q.money == 750, "listed item or money: " .. tostring(q.reward) .. " " .. tostring(q.money))
	-- the older API, and a hidden amount is left out, not compared
	C_QuestOffer = nil
	GetQuestCurrencyID = function() return 3402 end
	GetQuestCurrencyInfo = function() return "Merchant's Favor", 1, MOCK.Secret(10), 1 end
	crateWindow(91904)
	check(EverlookDBData.quest[91904].currency == nil, "hidden currency amount saved")
	GetQuestCurrencyInfo = function() return "Merchant's Favor", 1, 15, 1 end
	crateWindow(91904)
	check(EverlookDBData.quest[91904].currency == "3402x15", "older API: " .. tostring(EverlookDBData.quest[91904].currency))
	GetNumRewardCurrencies, GetQuestCurrencyID, GetQuestCurrencyInfo = nil, nil, nil
	GetNumQuestRewards, GetRewardMoney = function() return 0 end, function() return 0 end
	MOCK.RunTimers()
end)

step("reward window on Forever: no GetNumRewardCurrencies, the list by quest id or the offer index by index", function()
	GetNumRewardCurrencies, GetQuestCurrencyID, GetQuestCurrencyInfo = nil, nil, nil
	local errsBefore = EverlookDBData.health and EverlookDBData.health.errors or 0
	C_QuestInfoSystem = { GetQuestRewardCurrencies = function(qid)
		if qid == 91910 then return { { currencyID = 3402, totalRewardAmount = 12, baseRewardAmount = 10 } } end
		return {}
	end }
	crateWindow(91910)
	check(EverlookDBData.quest[91910].currency == "3402x12", "C_QuestInfoSystem list: " .. tostring(EverlookDBData.quest[91910].currency))
	-- nothing by quest id: the offer window, asked until it has no more
	C_QuestOffer = { GetQuestRewardCurrencyInfo = function(kind, i)
		if kind == "reward" and i == 1 then return { currencyID = 3402, totalRewardAmount = 10 } end
		if kind == "reward" and i == 2 then return { currencyID = 2032, totalRewardAmount = MOCK.Secret(5) } end
	end }
	crateWindow(91911)
	check(EverlookDBData.quest[91911].currency == "3402x10", "offer by index: " .. tostring(EverlookDBData.quest[91911].currency))
	check((EverlookDBData.health and EverlookDBData.health.errors or 0) == errsBefore, "a missing quest currency API was called")
	C_QuestInfoSystem, C_QuestOffer = nil, nil
	MOCK.RunTimers()
end)

step("turn-in: what it really gave goes to the quest, bonus amounts as a spread", function()
	MOCK.RunTimers() -- no window open
	local q = EverlookDBData.quest[91901]
	q.got = nil
	MOCK.Fire("QUEST_TURNED_IN", 91901, 0, 750)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 110, 10)
	MOCK.Fire("CHAT_MSG_CURRENCY", "You receive currency: " .. FAVOR .. " x10.")  -- the same gain again: not counted twice
	MOCK.Fire("CHAT_MSG_LOOT", "You receive item: " .. itemLink(248801) .. "x3.")
	MOCK.Fire("CHAT_MSG_LOOT", "You receive loot: " .. itemLink(2589) .. ".")     -- looting, not the quest
	MOCK.time = MOCK.time + 1
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 111, 1)                              -- Performance Bonus
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 101, -10)                            -- spent: not a reward
	MOCK.RunTimers()
	check(q.got and q.got.n == 1, "turn-in not watched")
	check(q.got.c[3402][11] == 1 and q.got.c[3402][10] == nil, "Favor with bonus: " .. tostring(q.got.c[3402][11]))
	check(q.got.i[248801][3] == 1 and q.got.i[2589] == nil, "received items")
	-- the next one: the gain arrives just before the event; one after the window is not the quest's
	MOCK.time = MOCK.time + 10
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 121, 10)
	MOCK.time = MOCK.time + 0.5
	MOCK.Fire("QUEST_TURNED_IN", 91901, 0, 750)
	MOCK.time = MOCK.time + 5
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 131, 10)
	MOCK.RunTimers()
	check(q.got.n == 2 and q.got.c[3402][10] == 1 and q.got.c[3402][11] == 1, "second turn-in: " .. tostring(q.got.c[3402][10]))
	-- an old gain (long before) is not taken
	MOCK.time = MOCK.time + 10
	MOCK.Fire("QUEST_TURNED_IN", 91901, 0, 750)
	MOCK.RunTimers()
	check(q.got.n == 3 and q.got.c[3402][10] == 1, "a gain from before the window counted")
end)

step("turn-in: a hidden amount is not compared; the chat line stands in for it", function()
	local q = EverlookDBData.quest[91904]
	MOCK.Fire("QUEST_TURNED_IN", 91904, 0, 500)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, MOCK.Secret(140), MOCK.Secret(12))
	MOCK.Fire("CHAT_MSG_CURRENCY", "You receive currency: " .. FAVOR .. " x12.")
	MOCK.Fire("CHAT_MSG_CURRENCY", MOCK.Secret("You receive currency: " .. FAVOR .. " x99."))
	MOCK.Fire("CHAT_MSG_LOOT", "You receive item: " .. itemLink(248802) .. ".")
	MOCK.RunTimers()
	check(q.got.n == 1 and q.got.c[3402][12] == 1, "chat fallback")
	check(q.got.i[248802][1] == 1, "single item line")
	-- a second turn-in closes the first one's window at once
	MOCK.Fire("QUEST_TURNED_IN", 91904, 0, 500)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 150, 10)
	MOCK.Fire("QUEST_TURNED_IN", 91901, 0, 750)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 165, 15)
	MOCK.RunTimers()
	check(q.got.n == 2 and q.got.c[3402][10] == 1, "first window")
	check(EverlookDBData.quest[91901].got.c[3402][15] == 1, "second window")
end)

step("turn-in: nothing is watched while recording is paused", function()
	local q = EverlookDBData.quest[91904]
	ns.SetPaused(true)
	MOCK.Fire("QUEST_TURNED_IN", 91904, 0, 500)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3402, 175, 10)
	MOCK.RunTimers()
	ns.SetPaused(false)
	check(q.got.n == 2 and q.got.c[3402][10] == 1, "watched while paused")
end)

step("settings from the save pop-up's time lose its options", function()
	EverlookDBSettings.saveReminder, EverlookDBSettings.reminderMinutes = true, 20
	ns.InitSettings(EverlookDBData)
	check(EverlookDBSettings.saveReminder == nil and EverlookDBSettings.reminderMinutes == nil, "old options kept")
	check(ns.app:GetSetting("savereminder") == nil and ns.app:GetSetting("reminderminutes") == nil, "old settings still offered")
end)

step("a title line that names an owner (Bob's Companion) is never kept", function()
	check(ns.OwnerTitle("Bob's Companion") and ns.OwnerTitle("Zoë's Pet"), "owner line not recognised")
	check(not ns.OwnerTitle("<Weapon Merchant>") and not ns.OwnerTitle("Weapon Merchant"), "a real title taken for an owner line")
end)

step("quest completion: a title holding the player's name is not saved", function()
	local me = MOCK.units.player.name
	local secrets = MOCK.secretsOn
	MOCK.secretsOn = false
	GetQuestID = function() return 95811 end
	GetTitleText = function() return "A letter for " .. me end
	MOCK.Fire("QUEST_COMPLETE")
	local q = EverlookDBData.quest[95811]
	MOCK.secretsOn = secrets
	check(q and q.title == nil, "title with the player's name saved: " .. tostring(q and q.title))
end)

---------------------------------------------------------------------------------------------------------------
-- Hunters: fresh tames and Beast Lore (Beasts.lua)

-- A small world for the hunter steps: a wild beast as the target, the player's pet, its spellbook and tooltip lines.
local H = { guids = {}, levels = {}, families = {}, petSpells = {}, lines = {}, secretLine = false }
local NAMES = { [17253] = "Bite", [17255] = "Bite", [17256] = "Bite", [23099] = "Dash", [23109] = "Dash",
	[24450] = "Prowl", [1263099] = "Faster Attack I", [1263100] = "Faster Attack II", [26064] = "Shell Shield" }
local saved = {}
local function stub(name, fn) if saved[name] == nil then saved[name] = _G[name] or false end; _G[name] = fn end
local function unstubAll() for k, v in pairs(saved) do _G[k] = v or nil end; saved = {} end
local function hunterWorld()
	stub("UnitGUID", function(u) return H.guids[u] end)
	stub("UnitLevel", function(u) return H.levels[u] end)
	stub("UnitCreatureFamily", function(u) local f = H.families[u]; if f then return f[1], f[2] end end)
	stub("UnitAttackSpeed", function(u) if u == "pet" then return 1.8, nil end end)
	stub("C_PetInfo", { GetPetTrainingPoints = function() return 24, 0 end, GetPetFoodTypes = function() return { "Meat", "Fish" } end })
	stub("PET_DIET_TEMPLATE", "Diet: %s")
	stub("TAMEABLE", "Tameable")
	stub("C_SpellBook", {
		HasPetSpells = function() return #H.petSpells, "PET" end,
		GetSpellBookItemInfo = function(i) local s = H.petSpells[i]; return s and { spellID = s[1], isPassive = s[2], name = "Wolfie's " .. s[1] } end,
	})
	stub("C_UnitAuras", { GetAuraDataByIndex = function(u, i)
		if u ~= "pet" then return nil end
		return ({ { spellId = 1263100, duration = 0 }, { spellId = 999, duration = 30 } })[i]
	end })
	stub("C_Spell", { GetSpellName = function(id) return NAMES[id] or ("Spell" .. id) end })
	stub("C_TooltipInfo", { GetUnit = function(u)
		if u ~= "target" then return nil end
		local out = {}
		for i, t in ipairs(H.lines) do out[i] = { leftText = (H.secretLine and i == 2) and MOCK.Secret(t) or t, type = 0 } end
		return { lines = out }
	end })
	ns.BeastsReady()
end
local function runTimers(n) for _ = 1, n or 10 do MOCK.RunTimers() end end
local function hasText(t, needle)
	for k, v in pairs(t) do
		if type(k) == "string" and k:find(needle, 1, true) then return true end
		if type(v) == "string" and v:find(needle, 1, true) then return true end
		if type(v) == "table" and hasText(v, needle) then return true end
	end
	return false
end
local LORE_BEFORE = { "Mangy Wolf", "Level 11 Beast (Wolf)", "Skinnable" }
local LORE_AFTER = { "Mangy Wolf", "Level 11 Beast (Wolf)", "Skinnable", "Tameable", "Diet: Meat", "Abilities: Bite (Rank 2), Dash (Rank 1)" }

step("ISO week buckets: no day, no time of day", function()
	check(ns.IsoWeek(os.time({ year = 2026, month = 11, day = 18, hour = 12 })) == "2026-W47", "2026-11-18")
	check(ns.IsoWeek(os.time({ year = 2021, month = 1, day = 1, hour = 12 })) == "2020-W53", "2021-01-01 belongs to 2020's week 53")
	check(ns.IsoWeek(os.time({ year = 2024, month = 12, day = 30, hour = 12 })) == "2025-W01", "2024-12-30 is week 1 of 2025")
end)

step("Beast Lore ability lines turn into spell ids in the client's language", function()
	hunterWorld()
	local ids = ns.SpellsIn("Abilities: Bite (Rank 3), Dash (Rank 1), Faster Attack II, Shell Shield")
	table.sort(ids)
	check(table.concat(ids, ",") == "17256,23099,26064,1263100", "got " .. table.concat(ids, ","))
	check(#ns.SpellsIn("Bite") == 0, "a many-rank ability without a rank was placed")
	unstubAll()
end)

step("fresh tame: the new pet's spellbook, auras, speed, level, family, training points, diet; never its name", function()
	hunterWorld()
	if ns.IsPaused() then ns.SetPaused(false) end
	H.guids.target = "Creature-0-1-2-3-3825-0000AB12CD"
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	H.levels.target, H.levels.pet = 12, 12
	H.families.pet = { "Cat", 2 }
	H.petSpells = {}   -- the spellbook arrives late
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "Ashenvale Panther", "cast-1", 1515)
	MOCK.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-1", 1515)
	H.guids.target = nil
	H.guids.pet = "Pet-0-1-2-3-3825-0100AB12CD"
	MOCK.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-1", 1515)
	MOCK.Fire("UNIT_PET", "player")
	runTimers(2)
	check(not EverlookDBData.beast[3825], "noted before the 30 seconds were up")
	H.petSpells = { { 17253, false }, { 24450, false }, { 1263100, true } }
	runTimers(10)
	local t = EverlookDBData.beast[3825] and EverlookDBData.beast[3825].tame
	check(t and t.n == 1, "tame not noted")
	check(t.lvl[12] == 1 and t.plvl[12] == 1 and t.fam[2] == 1, "levels / family")
	check(t.s[17253] == 1 and t.s[24450] == 1 and t.s[1263100] == 1 and t.pas[1263100] and not t.pas[17253], "spells / passive flag")
	check(t.set["17253,24450,1263100"] == 1, "whole list")
	check(t.aura[1263100] == 1 and not t.aura[999], "permanent auras only")
	check(t.spd["1.80"] == 1 and t.tp["12:24:0"] == 1 and t.diet.Meat == 1 and t.diet.Fish == 1, "speed / training points / diet")
	local key = next(EverlookDBData.beast[3825].wk)
	check(key and key:match("^1%.16%.1%.12345:%d%d%d%d%-W%d%d$"), "time bucket: " .. tostring(key))
	check(not hasText(EverlookDBData.beast, "Wolfie") and not hasText(EverlookDBData.beast, "Tester"), "a name was saved")
	-- the same pet again (a summon, a reload) is not a second tame
	MOCK.Fire("UNIT_PET", "player")
	runTimers(10)
	check(t.n == 1, "counted twice")
	unstubAll()
end)

step("a failed tame, then calling an old pet, notes nothing", function()
	hunterWorld()
	H.guids.target = "Creature-0-1-2-3-1131-0000AB12CE"
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	H.levels.target = 9
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "Mangy Wolf", "cast-2", 1515)
	MOCK.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-2", 1515)
	H.guids.pet = "Pet-0-1-2-3-3825-0100FFFFFF"   -- the old cat: another creature id
	H.petSpells = { { 17253, false } }
	MOCK.Fire("UNIT_PET", "player")
	runTimers(10)
	check(not EverlookDBData.beast[1131], "an old pet was taken for a tame")
	unstubAll()
end)

step("Beast Lore: the lines it adds, as the game gives them, spell ids, level and a count of reads", function()
	hunterWorld()
	H.guids.target = "Creature-0-1-2-3-1131-0000AB12CF"
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	H.levels.target = 11
	H.lines = LORE_BEFORE
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "Mangy Wolf", "cast-3", 1462)
	H.lines = LORE_AFTER
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 1462)
	runTimers(4)
	local L = EverlookDBData.beast[1131] and EverlookDBData.beast[1131].lore
	check(L and L.n == 1 and L.lvl[11] == 1, "read not counted")
	check(L.t and L.t.Tameable == 1, "tameable line")
	check(L.d and L.d["Diet: Meat"] == 1, "diet line")
	check(L.a and L.a["Abilities: Bite (Rank 2), Dash (Rank 1)"] == 1, "ability line")
	check(L.s[17255] == 1 and L.s[23099] == 1, "spell ids")
	check(not hasText(L, "Skinnable") and not hasText(L, "Level 11") and not hasText(L, "Mangy Wolf"), "the usual lines were kept")
	-- a second cast is a second read
	H.lines = LORE_BEFORE
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "Mangy Wolf", "cast-4", 1462)
	H.lines = LORE_AFTER
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 1462)
	runTimers(4)
	check(L.n == 2 and L.s[17255] == 2 and L.a["Abilities: Bite (Rank 2), Dash (Rank 1)"] == 2, "second read")
	-- a read with a line hidden from addons (combat) is skipped
	H.secretLine = true
	H.lines = LORE_BEFORE
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "Mangy Wolf", "cast-5", 1462)
	H.lines = LORE_AFTER
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-5", 1462)
	runTimers(4)
	check(L.n == 2, "a read with hidden values was counted")
	H.secretLine = false
	unstubAll()
end)

step("beasts: each spawn's level counted once, so the level spread shows", function()
	hunterWorld()
	H.guids.target = "Creature-0-1-2-3-1131-0000AB1300"
	H.levels.target = 10
	H.families.target = { "Wolf", 1 }
	stub("UnitExists", function(u) return u == "target" end)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitPlayerControlled", function() return false end)
	stub("UnitName", function(u) if u == "target" then return "Mangy Wolf" end end)
	stub("UnitHealthMax", function() return 100 end)
	stub("UnitClassification", function() return "normal" end)
	stub("UnitCreatureType", function() return "Beast" end)
	stub("UnitReaction", function() return 2 end)
	stub("CheckInteractDistance", function() return false end)
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	H.guids.target = "Creature-0-1-2-3-1131-0000AB1301"
	H.levels.target = 11
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	local lvl = EverlookDBData.npc[1131] and EverlookDBData.npc[1131].lvl
	check(lvl and lvl[10] == 1 and lvl[11] == 1, "levels: " .. tostring(lvl and lvl[10]))
	unstubAll()
end)

-- A creature next to the player, seen on its nameplate every second: one spawn, one count.
local function nearWorld(guids)
	local plates = {}
	for i, g in ipairs(guids) do plates[i] = { namePlateUnitToken = "nameplate" .. i } end
	local function guidOf(u) local i = tonumber(tostring(u):match("^nameplate(%d+)$")); return i and guids[i] end
	stub("UnitGUID", guidOf)
	stub("UnitExists", function(u) return guidOf(u) ~= nil end)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitPlayerControlled", function() return false end)
	stub("UnitName", function(u) return guidOf(u) and "Kobold Vermin" end)
	stub("UnitLevel", function() return 2 end)
	stub("UnitHealthMax", function() return 50 end)
	stub("UnitClassification", function() return "normal" end)
	stub("UnitCreatureType", function() return "Humanoid" end)
	stub("UnitCreatureFamily", function() return nil end)
	stub("UnitReaction", function() return 2 end)
	stub("CheckInteractDistance", function() return true end)
	local whereCalls = 0
	stub("C_Map", {
		GetBestMapForUnit = function() whereCalls = whereCalls + 1; return 1429 end,
		GetPlayerMapPosition = function() return { GetXY = function() return 0.4, 0.6 end } end,
	})
	stub("C_NamePlate", { GetNamePlates = function() return plates end })
	return function() return whereCalls end
end

step("spawns: a creature you stand next to counts once a session, not once a second", function()
	local whereCalls = nearWorld({ "Creature-0-1-2-3-6-0000AA0001", "Creature-0-1-2-3-6-0000AA0002" })
	EverlookDBData.npc[6] = nil
	MOCK.time = MOCK.time + 1
	local before = ns.Status().unsaved
	for _ = 1, 30 do MOCK.time = MOCK.time + 1; MOCK.RunTimers() end
	local cells = EverlookDBData.npc[6] and EverlookDBData.npc[6].p and EverlookDBData.npc[6].p[1429]
	check(cells and cells["400:600"] == 2 and cells.n == 1, "two spawns, 30 s: " .. tostring(cells and cells["400:600"]))
	MOCK.time = MOCK.time + 1
	local unsaved = ns.Status().unsaved
	check(unsaved - before <= 4, "changed-since-save counts every second: " .. (unsaved - before))
	-- the player's position is read once a tick, not once per plate (two plates, 30 ticks)
	check(whereCalls() <= 30, "where() per plate: " .. whereCalls())
	-- looting the same spawn's corpse doesn't count it again
	stub("GetNumLootItems", function() return 1 end)
	stub("GetLootSlotLink", function() return "|Hitem:2589:|h[Linen Cloth]|h" end)
	stub("GetLootSourceInfo", function() return "Creature-0-1-2-3-6-0000AA0001", 1 end)
	stub("IsFishingLoot", function() return false end)
	stub("GetMoney", function() return 0 end)
	MOCK.Fire("LOOT_OPENED")
	MOCK.Fire("LOOT_CLOSED")
	check(cells["400:600"] == 2, "corpse counted the spawn again: " .. cells["400:600"])
	unstubAll()
end)

step("spawns: counts inflated by older versions become 1 once (sightings stay sightings)", function()
	local data = { npc = {
		[1] = { p = { [1429] = { n = 3, ["10:10"] = 408, ["15:10"] = 1, ["20:20"] = 7 } } },
		[2] = { p = { [229] = { n = 40 } } },   -- an instance, no positions
	}, obj = { [3] = { p = { [1429] = { n = 1, ["10:10"] = 5 } } } } }
	ns.NormalizeSpots(data)
	local c = data.npc[1].p[1429]
	check(c["10:10"] == 1 and c["15:10"] == 1 and c["20:20"] == 1 and c.n == 3, "cells not capped")
	check(data.npc[2].p[229].n == 1, "instance sightings: " .. data.npc[2].p[229].n)
	check(data.obj[3].p[1429]["10:10"] == 5, "node loot counts touched")
	data.npc[1].p[1429]["10:10"] = 2
	check(ns.NormalizeSpots(data) == 0 and data.npc[1].p[1429]["10:10"] == 2, "normalized twice")
	check(EverlookDBData.spotFormat == 2, "the real data file not marked")
end)

step("seen sets stay bounded and remember the newest keys", function()
	local s = ns.SeenSet(3)
	for i = 1, 10 do s.add(i) end
	check(s.has(10) and s.has(9) and s.has(7) and not s.has(1), "wrong keys kept")
end)

step("vendor: read once when every item is known, again a moment later when some were still loading", function()
	local reads, missingLinks = 0, 0
	stub("UnitGUID", function(u) if u == "npc" then return "Creature-0-1-2-3-1250-0000BB0001" end end)
	stub("UnitExists", function() return false end)
	stub("UnitReaction", function() return 5 end)
	stub("GetMerchantNumItems", function() reads = reads + 1; return 2 end)
	stub("GetMerchantItemLink", function(slot) if slot == 2 and missingLinks > 0 then missingLinks = missingLinks - 1; return nil end return "|Hitem:" .. (100 + slot) .. ":|h[x]|h" end)
	stub("C_MerchantFrame", { GetItemInfo = function() return { price = 10, stackCount = 1, numAvailable = -1 } end })
	MOCK.Fire("MERCHANT_SHOW")
	runTimers(3)
	check(reads == 1, "every item known, read " .. reads .. " times")
	reads, missingLinks = 0, 1
	MOCK.Fire("MERCHANT_SHOW")
	runTimers(3)
	check(reads == 2 and EverlookDBData.vendor[1250].i[102], "an item still loading: read " .. reads .. " times")
	unstubAll()
end)

step("status names the beasts", function()
	MOCK.log = {}
	SlashCmdList.EVERLOOKDB("status")
	check(table.concat(MOCK.log, " "):find("Beast abilities: 2 beasts (1 tames, 2 Beast Lore reads)", 1, true), table.concat(MOCK.log, " / "))
end)

-- A loot window: { [guid] = { item ids } }, one slot per item
local function openLoot(sources)
	local slots = {}
	for guid, items in pairs(sources) do
		for _, id in ipairs(items) do slots[#slots + 1] = { guid = guid, id = id } end
	end
	stub("GetNumLootItems", function() return #slots end)
	stub("GetLootSlotLink", function(i) return "|Hitem:" .. slots[i].id .. ":|h[x]|h" end)
	stub("GetLootSourceInfo", function(i) return slots[i].guid, 1 end)
	stub("IsFishingLoot", function() return false end)
	stub("GetMoney", function() return 0 end)
	MOCK.Fire("LOOT_READY")
	MOCK.Fire("LOOT_OPENED")
	MOCK.Fire("LOOT_CLOSED")
end

step("loot: a skinning cast counts for one loot window, not the next corpse looted soon after", function()
	local L = EverlookDBData.loot
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613)  -- Skinning (Spell8613 in the mock)
	openLoot({ ["Creature-0-1-2-3-113-0000C00001"] = { 2318 } })
	MOCK.time = MOCK.time + 1
	openLoot({ ["Creature-0-1-2-3-113-0000C00002"] = { 2672 } })
	check(L["s:113"] and L["s:113"].n == 1 and L["s:113"].i[2318], "skinning not counted")
	check(L["u:113"] and L["u:113"].i[2672] and not L["s:113"].i[2672], "the next corpse counted as skinned")
	unstubAll()
end)

step("loot: a world object's name is the tooltip just before it, never an older one", function()
	stub("GameTooltipTextLeft1", { GetText = function() return MOCK.tip end })
	GameTooltip.GetOwner = function() return UIParent end
	local show = GameTooltip:GetScript("OnShow")
	MOCK.tip = "Chair"; show(GameTooltip)
	MOCK.tip = MOCK.Secret("Doan's Strongbox"); show(GameTooltip)    -- hidden in an instance
	openLoot({ ["GameObject-0-1-2-3-103821-0000D00001"] = { 7146 } })
	check(EverlookDBData.obj[103821] and EverlookDBData.obj[103821].name == nil, "an older tooltip named the object")
	MOCK.tip = "Solid Chest"; show(GameTooltip)
	openLoot({ ["GameObject-0-1-2-3-2855-0000D00002"] = { 1710 } })
	MOCK.time = MOCK.time + 2
	openLoot({ ["GameObject-0-1-2-3-2689-0000D00003"] = { 4483 } })
	check(EverlookDBData.obj[2855].name == "Solid Chest", "object name")
	check(EverlookDBData.obj[2689].name == nil, "a name used twice")
	GameTooltip.GetOwner = nil
	unstubAll()
end)

step("vendor: a currency cost is saved by its id, which the site reads; older saved names are fixed", function()
	stub("UnitGUID", function(u) if u == "npc" then return "Creature-0-1-2-3-256730-0000BB0002" end end)
	stub("UnitExists", function() return false end)
	stub("UnitReaction", function() return 5 end)
	stub("GetMerchantNumItems", function() return 2 end)
	stub("GetMerchantItemLink", function(slot) return "|Hitem:" .. (251418 + slot) .. ":|h[x]|h" end)
	stub("C_MerchantFrame", { GetItemInfo = function() return { price = 0, stackCount = 1, numAvailable = -1, hasExtendedCost = true } end })
	stub("GetMerchantItemCostInfo", function() return 1 end)
	stub("GetMerchantItemCostItem", function(slot)
		if slot == 1 then return 1, 60, nil, "Merchant's Favor" end   -- a currency: only its name
		return 1, 2, "|Hitem:2589:|h[Linen Cloth]|h", nil
	end)
	stub("C_CurrencyInfo", {
		GetCurrencyListSize = function() return 2 end,
		GetCurrencyListInfo = function(i) return ({ { name = "Miscellaneous", isHeader = true }, { name = "Merchant's Favor" } })[i] end,
		GetCurrencyListLink = function(i) if i == 2 then return "|Hcurrency:3402:0|h[Merchant's Favor]|h" end end,
	})
	MOCK.Fire("MERCHANT_SHOW")
	MOCK.Fire("MERCHANT_CLOSED")
	runTimers(3)
	local v = EverlookDBData.vendor[256730].i
	check(v[251419].cost == "currency:3402x60", "currency cost: " .. tostring(v[251419].cost))
	check(v[251420].cost == "item:2589x2", "item cost: " .. tostring(v[251420].cost))
	local data = { vendor = { [1] = { i = { [5] = { cost = "currency:Merchant's Favorx200" }, [6] = { cost = "currency:Honor Pointsx5" } } } } }
	check(ns.FixVendorCosts(data) == 1, "older costs not fixed")
	check(data.vendor[1].i[5].cost == "currency:3402x200" and data.vendor[1].i[6].cost == "currency:Honor Pointsx5", "fixed wrongly")
	unstubAll()
end)

step("quests: a hand-in window notes the title; an objective still loading doesn't replace a full list", function()
	GetQuestID = function() return 7791 end
	GetTitleText = function() return "A Donation of Wool" end
	stub("GetNumQuestItems", function() return 1 end)
	stub("GetQuestItemLink", function() return "|Hitem:2592:|h[Wool Cloth]|h" end)
	stub("GetQuestItemInfo", function() return "Wool Cloth", 1, 60 end)
	MOCK.Fire("QUEST_PROGRESS")
	local q = EverlookDBData.quest[7791]
	check(q.title == "A Donation of Wool" and q.needs == "2592x60", "hand-in: " .. tostring(q.title) .. " " .. tostring(q.needs))
	local text = ""
	stub("C_QuestLog", {
		GetLogIndexForQuestID = function() return 1 end,
		GetInfo = function() return { title = "Bounty", level = 10 } end,
		GetQuestObjectives = function() return { { type = "item", numRequired = 8, text = text } } end,
	})
	MOCK.Fire("QUEST_ACCEPTED", 5545)
	check(EverlookDBData.quest[5545].objectives == nil, "an empty objective saved")
	text = "0/8 Bundle of Wood"
	runTimers(2)
	check(EverlookDBData.quest[5545].objectives[1] == "item|8|Bundle of Wood", "objective after loading: " .. tostring(EverlookDBData.quest[5545].objectives))
	text = ""
	MOCK.Fire("QUEST_ACCEPTED", 5545)
	runTimers(2)
	check(EverlookDBData.quest[5545].objectives[1] == "item|8|Bundle of Wood", "full list replaced")
	unstubAll()
end)

step("where an item came from: bought, given, on taking a quest, crafted, mailed, unexplained", function()
	local got = function(item) return EverlookDBData.got[item] or {} end
	local push = function(id) MOCK.Fire("CHAT_MSG_LOOT", "You receive item: " .. itemLink(id) .. ".") end
	MOCK.time = MOCK.time + 200
	-- bought: the purchase asked for, then its line; buying back (no purchase asked for) says nothing
	stub("UnitGUID", function(u) if u == "npc" then return "Creature-0-1-2-3-4561-0000BB0009" end end)
	stub("UnitExists", function() return false end)
	stub("UnitReaction", function() return 5 end)
	stub("GetMerchantNumItems", function() return 1 end)
	stub("GetMerchantItemLink", function() return itemLink(274395) end)
	stub("C_MerchantFrame", { GetItemInfo = function() return { price = 50000, stackCount = 1, numAvailable = 2 } end })
	MOCK.Fire("MERCHANT_SHOW")
	BuyMerchantItem(1, 1)
	push(274395)
	push(2589)
	MOCK.Fire("MERCHANT_CLOSED")
	check(got(274395)["v:4561"] == 1, "purchase not noted")
	check(not EverlookDBData.got[2589], "a buyback noted")
	local e = EverlookDBData.vendor[4561].i[274395]
	check(e.limited == 1 and e.max == 2, "limited stock: " .. tostring(e.limited) .. " " .. tostring(e.max))
	-- given while talking to an NPC
	MOCK.Fire("GOSSIP_SHOW")
	push(242361)
	MOCK.Fire("GOSSIP_CLOSED")
	local w = {}; for k in pairs(got(242361)) do w[#w + 1] = k end
	check(got(242361)["g:4561"] == 1, "given by an NPC: " .. table.concat(w, ","))
	unstubAll()
	-- given on taking a quest (and not later)
	MOCK.Fire("QUEST_ACCEPTED", 1, 9001)
	push(5000)
	MOCK.time = MOCK.time + 5
	push(5001)
	check(got(5000)["qa:9001"] == 1, "quest item not noted")
	check(got(5001)["?:1429"] == 1 and not got(5001)["qa:9001"], "a later item taken for the quest's")
	-- crafted: the spell just cast
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 7421)
	MOCK.Fire("CHAT_MSG_LOOT", "You create: " .. itemLink(6218) .. ".")
	check(got(6218)["cr:7421"] == 1, "crafted")
	-- mail: an NPC's counts; a player's and the auction house's never
	MOCK.time = MOCK.time + 10
	MOCK.mail = { { canReply = false, items = { itemLink(13509) } }, { canReply = true, items = { itemLink(13510) } },
		{ canReply = false, invoice = "seller", items = { itemLink(13511) } } }
	MOCK.Fire("MAIL_SHOW")
	TakeInboxItem(1, 1); TakeInboxItem(2, 1); AutoLootMailItem(3)
	push(13509)
	MOCK.Fire("MAIL_CLOSED")
	check(got(13509).m == 1 and not got(13509)["?:1429"], "NPC mail")
	check(not EverlookDBData.got[13510] and not EverlookDBData.got[13511], "a player's or the AH's mail noted")
	-- a trade with a player says nothing
	MOCK.Fire("TRADE_SHOW"); push(4306); MOCK.Fire("TRADE_CLOSED")
	check(not EverlookDBData.got[4306], "a trade noted")
	-- the data names no player
	for _, ways in pairs(EverlookDBData.got) do
		for way in pairs(ways) do check(way:match("^[%a?]+:?%d*$"), "odd way " .. way) end
	end
end)

step("loot: an item opened from the bags or disenchanted is counted under that item; a potion before a hidden corpse is not", function()
	local L = EverlookDBData.loot
	MOCK.time = MOCK.time + 10
	MOCK.bag = { { id = 5523, loot = true }, { id = 10000 }, { id = 118, loot = false } }
	C_Container.UseContainerItem(0, 1)
	openLoot({ ["Item-0-0-0-00000ABC"] = { 7909, 5498 } })
	check(L["i:5523"] and L["i:5523"].n == 1 and L["i:5523"].i[7909][1] == 1, "clam not counted")
	MOCK.time = MOCK.time + 10
	C_Container.UseContainerItem(0, 1)
	openLoot({ ["Item-0-0-0-00000ABD"] = { 7909 } })
	check(L["i:5523"].n == 2 and L["i:5523"].i[7909][1] == 2 and L["i:5523"].i[5498][1] == 1, "second clam")
	-- disenchanting: the cast, then the item clicked
	MOCK.time = MOCK.time + 10
	MOCK.targeting = true
	C_Container.PickupContainerItem(0, 2)
	MOCK.targeting = false
	MOCK.time = MOCK.time + 3  -- the cast
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 13262)
	openLoot({ ["Item-0-0-0-00000ABE"] = { 10940 } })
	check(L["d:10000"] and L["d:10000"].i[10940], "disenchant not counted")
	check(not L["i:10000"], "disenchant counted as opened")
	-- a potion drunk, then a corpse whose source the game hides
	MOCK.time = MOCK.time + 10
	C_Container.UseContainerItem(0, 3)
	openLoot({ [MOCK.Secret("Creature-0-1-2-3-99-0000C00001")] = { 2589 } })
	check(not L["i:118"] and not L["d:118"], "a potion taken for a container")
	MOCK.bag = {}
	unstubAll()
end)

step("bag clicks the hooks never see: a clam, a disenchant and an item used, told by the lock and the bags", function()
	local L = EverlookDBData.loot
	local got = function(item) return EverlookDBData.got[item] or {} end
	local push = function(id) MOCK.Fire("CHAT_MSG_LOOT", "You receive item: " .. itemLink(id) .. ".") end
	MOCK.bagSlots, MOCK.bagIDs = 8, true
	-- a clam opened with a bag click: the game locks it while its loot shows
	MOCK.time = MOCK.time + 20
	MOCK.bag = { { id = 7973, loot = true, locked = true, n = 3 }, { id = 11138, n = 1 } }
	openLoot({ ["Item-0-0-0-00000B01"] = { 4655 } })
	check(L["i:7973"] and L["i:7973"].n == 1 and L["i:7973"].i[4655], "locked clam not counted")
	-- the game told it locked it (ITEM_LOCKED), and it isn't locked any more when the window shows
	MOCK.time = MOCK.time + 20
	MOCK.bag[1].locked = false
	MOCK.Fire("ITEM_LOCKED", 0, 1)
	openLoot({ ["Item-0-0-0-00000B02"] = { 4655 } })
	check(L["i:7973"].n == 2, "ITEM_LOCKED clam: " .. L["i:7973"].n)
	-- a clam used up as its window closes: told by the bag update after it
	MOCK.time = MOCK.time + 20
	MOCK.Fire("BAG_UPDATE_DELAYED")
	stub("GetNumLootItems", function() return 1 end)
	stub("GetLootSlotLink", function() return "|Hitem:5503:|h[x]|h" end)
	stub("GetLootSourceInfo", function() return "Item-0-0-0-00000B03", 1 end)
	stub("IsFishingLoot", function() return false end)
	stub("GetMoney", function() return 0 end)
	MOCK.Fire("LOOT_READY"); MOCK.Fire("LOOT_OPENED"); MOCK.Fire("LOOT_CLOSED")
	check(L["i:7973"].n == 2, "counted before the item was told")
	MOCK.bag[1].n = 2
	MOCK.Fire("BAG_UPDATE_DELAYED")
	check(L["i:7973"].n == 3 and L["i:7973"].i[5503], "clam told by the bags after closing")
	unstubAll()
	-- disenchanting with a bag click: the item locked while the cast lasts
	MOCK.time = MOCK.time + 20
	MOCK.bag[2].locked = true
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-1", 13262)
	MOCK.time = MOCK.time + 3
	MOCK.bag[2] = nil  -- gone when the cast ends
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 13262)
	openLoot({ ["Item-0-0-0-00000B04"] = { 10940 } })
	check(L["d:11138"] and L["d:11138"].n == 1 and L["d:11138"].i[10940], "locked disenchant not counted")
	-- nothing seen locked: the item that left the bags during the cast
	MOCK.time = MOCK.time + 20
	MOCK.bag[2] = { id = 15200, n = 1 }
	MOCK.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-2", 13262)
	MOCK.time = MOCK.time + 3
	MOCK.bag[2] = nil
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 13262)
	openLoot({ ["Item-0-0-0-00000B05"] = { 10938 } })
	check(L["d:15200"] and L["d:15200"].i[10938] and not L["i:15200"], "disenchant by the bags")
	-- an item used that makes another: the one that left the bags, if using it does something
	stub("GetItemSpell", function(id) if id == 6948 or id == 17202 then return "Use", 1 end end)
	local function settle() MOCK.Fire("BAG_UPDATE_DELAYED"); MOCK.time = MOCK.time + 20; MOCK.Fire("BAG_UPDATE_DELAYED") end
	MOCK.bag = { { id = 17202, n = 2 }, { id = 2589, n = 5 } }
	settle()
	MOCK.bag[1].n = 1
	push(17197)
	check(got(17197)["use:17202"] == 1, "item used, told by the bags")
	-- the line first, the bag update just after: moved from unexplained to the item used
	settle()
	push(17198)
	check(got(17198)["?:1429"] == 1, "unexplained first")
	MOCK.bag[1] = nil
	MOCK.Fire("BAG_UPDATE_DELAYED")
	check(got(17198)["use:17202"] == 1 and not got(17198)["?:1429"], "not moved to the item used")
	-- cloth handed over (no use) is not an item used
	settle()
	MOCK.bag[2].n = 4
	push(17199)
	check(got(17199)["?:1429"] == 1 and not got(17199)["use:2589"], "an item with no use taken for one used")
	-- ITEM_LOCKED on an item that does something
	MOCK.bag = { { id = 6948, n = 1 } }
	settle()
	MOCK.Fire("ITEM_LOCKED", 0, 1)
	push(17200)
	check(got(17200)["use:6948"] == 1, "locked item used")
	MOCK.bag, MOCK.bagSlots, MOCK.bagIDs = {}, 0, nil
	MOCK.Fire("BAG_UPDATE_DELAYED")
	unstubAll()
end)

step("buying from a merchant right after a hand-in is not a quest reward", function()
	local q = EverlookDBData.quest[91904]
	stub("GetMerchantNumItems", function() return 0 end)
	MOCK.Fire("QUEST_TURNED_IN", 91904, 0, 500)
	MOCK.Fire("MERCHANT_SHOW")
	MOCK.Fire("CHAT_MSG_LOOT", "You receive item: " .. itemLink(159) .. "x5.")
	MOCK.Fire("MERCHANT_CLOSED")
	MOCK.RunTimers()
	check(q.got.n == 3 and not q.got.i[159], "a purchase counted as a reward")
	unstubAll()
end)

step("login drops saved titles that name an owner", function()
	EverlookDBData.npc[248463] = { name = "Rumbler", title = "Nimsy's Pet" }
	EverlookDBData.npc[1481] = { name = "Bart Tidewater", title = "Captain of the Maiden's Virtue" }
	EverlookDBData.schema = 1  -- a file from before that step (Care.lua runs each step once per file)
	MOCK.Fire("PLAYER_LOGIN")
	check(EverlookDBData.npc[248463].title == nil, "owner title kept")
	check(EverlookDBData.npc[1481].title == "Captain of the Maiden's Virtue", "a real title dropped")
end)

---------------------------------------------------------------------------------------------------
-- GUID trust: GUIDs are only a "same spawn?" key in memory, and only while they are stable

local function resetTrust()
	ns.GuidTrust.stable = true
	ns.TrustCounts({ checked = 0, badFormat = 0, changed = 0 })
end

-- creatures of `npc` on nameplates next to the player; scramble: every UnitGUID call gives a new spawn part
local function plateWorld(npc, plates, scramble)
	local n = 0
	local shown = {}
	for i = 1, plates do shown[i] = { namePlateUnitToken = "nameplate" .. i } end
	local world = { shown = shown, npc = npc }
	local function isPlate(u) local i = tonumber(tostring(u):match("^nameplate(%d+)$")); return i and shown[i] ~= nil end
	stub("UnitGUID", function(u)
		if not isPlate(u) then return nil end
		if scramble then n = n + 1; return ("Creature-0-%d-0-%d-%d-%010X"):format(n, n * 7, world.npc, n) end
		return ("Creature-0-1-2-3-%d-%010X"):format(world.npc, tonumber(u:match("%d+")))
	end)
	stub("UnitExists", isPlate)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitPlayerControlled", function() return false end)
	stub("UnitName", function(u) return isPlate(u) and "Kobold Vermin" end)
	stub("UnitLevel", function() return 2 end)
	stub("UnitHealthMax", function() return 50 end)
	stub("UnitClassification", function() return "normal" end)
	stub("UnitCreatureType", function() return "Humanoid" end)
	stub("UnitCreatureFamily", function() return nil end)
	stub("UnitReaction", function() return 2 end)
	stub("CheckInteractDistance", function() return true end)
	stub("C_Map", {
		GetBestMapForUnit = function() return 1429 end,
		GetPlayerMapPosition = function() return { GetXY = function() return 0.4, 0.6 end } end,
	})
	stub("C_NamePlate", { GetNamePlates = function() local out = {}; for _, p in pairs(shown) do out[#out + 1] = p end; return out end })
	return world
end

local function tick(n) for _ = 1, n or 1 do MOCK.time = MOCK.time + 1; MOCK.RunTimers() end end

step("guid trust: steady GUIDs stay trusted; a GUID that changes on the next read is not", function()
	resetTrust()
	plateWorld(7, 2, false)
	tick(5)
	check(ns.GuidTrust.stable and ns.GuidTrust.counts.checked > 0 and ns.GuidTrust.counts.changed == 0, "steady GUIDs distrusted")
	unstubAll()
	plateWorld(7, 1, true)
	tick(1)
	check(not ns.GuidTrust.stable and ns.GuidTrust.counts.changed >= 1, "a changing GUID was trusted")
	unstubAll()
	-- a target that keeps its token (no target change) but shows a new GUID for the same NPC
	resetTrust()
	local g = "Creature-0-1-2-3-99-00000000A1"
	stub("UnitGUID", function(u) if u == "target" then return g end end)
	stub("UnitIsPlayer", function() return false end)
	tick(1)
	g = "Creature-0-9-2-8-99-00000000B7"
	tick(1)
	check(not ns.GuidTrust.stable, "the target's GUID changed and was still trusted")
	-- a real target change is not a GUID change
	resetTrust()
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	g = "Creature-0-1-2-3-99-00000000C3"
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	tick(2)
	check(ns.GuidTrust.stable, "a new target was taken for a changed GUID")
	unstubAll()
end)

step("stable GUIDs: two spawns of one NPC side by side count as two, each once", function()
	resetTrust()
	plateWorld(9, 2, false)
	tick(20)
	local cells = EverlookDBData.npc[9].p[1429]
	check(ns.GuidTrust.stable and cells["400:600"] == 2, "two spawns: " .. tostring(cells["400:600"]))
	unstubAll()
end)

step("unstable GUIDs: a creature you stand next to counts once by NPC and spot, again after 5 minutes out of sight", function()
	resetTrust()
	EverlookDBData.npc[8] = nil
	local w = plateWorld(8, 1, true)
	tick(30)
	local cells = EverlookDBData.npc[8].p[1429]
	check(not ns.GuidTrust.stable, "not distrusted")
	check(cells["400:600"] == 1, "30 s next to one creature: " .. tostring(cells["400:600"]))
	-- two plates of the same NPC on the same spot: we can't tell them apart, so one
	w.shown[2] = { namePlateUnitToken = "nameplate2" }
	tick(10)
	check(cells["400:600"] == 1, "same NPC, same spot, counted again: " .. cells["400:600"])
	-- out of sight for longer than 5 minutes: a new sighting
	w.shown[1], w.shown[2] = nil, nil
	tick(301)
	w.shown[1] = { namePlateUnitToken = "nameplate1" }
	tick(2)
	check(cells["400:600"] == 2, "back after 5 minutes: " .. cells["400:600"])
	unstubAll()
end)

step("unstable GUIDs: a corpse whose GUID differs per loot slot counts once; opened again soon, not again", function()
	resetTrust()
	ns.GuidTrust.stable = false
	stub("C_Map", {
		GetBestMapForUnit = function() return 1429 end,
		GetPlayerMapPosition = function() return { GetXY = function() return 0.4, 0.6 end } end,
	})
	local L = EverlookDBData.loot
	L["u:476"] = nil
	openLoot({ ["Creature-0-11-0-21-476-00000000F1"] = { 2589 }, ["Creature-0-12-0-22-476-00000000F2"] = { 2770 },
		["Creature-0-13-0-23-476-00000000F3"] = { 818 } })
	check(L["u:476"] and L["u:476"].n == 1, "one corpse counted " .. tostring(L["u:476"] and L["u:476"].n) .. " times")
	check(L["u:476"].i[2589][1] == 1 and L["u:476"].i[2770][1] == 1 and L["u:476"].i[818][1] == 1, "items lost")
	MOCK.time = MOCK.time + 5
	openLoot({ ["Creature-0-14-0-24-476-00000000F4"] = { 2589 } })
	check(L["u:476"].n == 1 and L["u:476"].i[2589][1] == 1, "the same corpse opened again was counted")
	MOCK.time = MOCK.time + 31
	openLoot({ ["Creature-0-15-0-25-476-00000000F5"] = { 2589 } })
	check(L["u:476"].n == 2 and L["u:476"].i[2589][1] == 2, "the next corpse half a minute later: " .. L["u:476"].n)
	unstubAll()
	-- stable GUIDs: two corpses of one NPC in one window are two
	resetTrust()
	L["u:477"] = nil
	openLoot({ ["Creature-0-1-2-3-477-00000000E1"] = { 2589 }, ["Creature-0-1-2-3-477-00000000E2"] = { 2589 } })
	check(L["u:477"].n == 2 and L["u:477"].i[2589][1] == 2, "stable: two corpses " .. L["u:477"].n)
	unstubAll()
end)

step("unstable GUIDs: a beast's level counts once per spot, not once per new GUID", function()
	resetTrust()
	ns.GuidTrust.stable = false
	EverlookDBData.npc[1132] = nil
	local n = 0
	stub("UnitGUID", function(u) if u == "target" then n = n + 1; return ("Creature-0-%d-0-0-1132-%010X"):format(n, n) end end)
	stub("UnitExists", function(u) return u == "target" end)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitPlayerControlled", function() return false end)
	stub("UnitName", function(u) if u == "target" then return "Timber Wolf" end end)
	stub("UnitLevel", function() return 10 end)
	stub("UnitCreatureFamily", function() return "Wolf", 1 end)
	stub("UnitClassification", function() return "normal" end)
	stub("UnitCreatureType", function() return "Beast" end)
	stub("UnitReaction", function() return 2 end)
	stub("UnitHealthMax", function() return 100 end)
	stub("CheckInteractDistance", function() return false end)
	for _ = 1, 3 do MOCK.Fire("PLAYER_TARGET_CHANGED") end
	check(EverlookDBData.npc[1132].lvl[10] == 1, "level counted " .. tostring(EverlookDBData.npc[1132].lvl[10]) .. " times")
	unstubAll()
end)

step("a creature GUID of a shape we don't know records nothing and is counted for the self-test", function()
	resetTrust()
	local before = ns.GuidTrust.counts.badFormat
	stub("UnitGUID", function(u) if u == "target" then return "Creature-0-1-2-3333-00AB" end end)
	stub("UnitExists", function(u) return u == "target" end)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitPlayerControlled", function() return false end)
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	check(EverlookDBData.npc[3333] == nil and EverlookDBData.npc[2] == nil, "a wrong id was saved")
	check(ns.GuidTrust.counts.badFormat == before + 1, "not counted")
	check(ns.parseGUID("Creature-0-1-2-3-6-0000AA0001") == "u" and ns.parseGUID("Creature-0-1-2-3-6") == nil, "parse")
	unstubAll()
end)

step("health: saved with the data as words and counts, never a GUID, a name or the realm", function()
	resetTrust()
	local cached = false
	local function f() end
	stub("GetItemInfo", function(id) if id == 2589 and cached then return "Linen Cloth" end end)
	-- the core APIs the mock doesn't have
	for _, name in ipairs({ "GetLootSourceInfo", "GetLootSlotLink", "GetNumLootItems", "GetMerchantItemLink", "GetMerchantNumItems", "GetQuestID" }) do
		if type(_G[name]) ~= "function" then stub(name, f) end
	end
	stub("C_QuestLog", { GetQuestObjectives = f })
	MOCK.Fire("PLAYER_LOGIN")
	local h = EverlookDBData.health
	check(h and h.build == "1.16.1.12345" and h.addon == "0.1.0-test", "build / addon: " .. tostring(h and h.build))
	check(EverlookDBData.build == "1.16.1.12345" and EverlookDBData.addon == "0.1.0-test", "data not tagged")
	check(h.realm == "ok" and h.item == "slow" and type(h.errors) == "number", "fields")
	check(h.missing == nil, "missing: " .. table.concat(h.missing or {}, ","))
	cached = true
	runTimers(2)
	check(h.item == "ok", "item info that loaded late: " .. tostring(h.item))
	check(h.guid == ns.GuidTrust.counts, "GUID counts not saved")
	check(not hasText(h, "Mock Realm") and not hasText(h, "Tester"), "a realm or name in the health")
	check(not hasText(EverlookDBData, "Creature-") and not hasText(EverlookDBData, "GameObject-")
		and not hasText(EverlookDBData, "Pet-0") and not hasText(EverlookDBData, "Player-"), "a GUID in the data file")
	-- the realm API answering "" (Forever since 71037), and a missing core API
	stub("GetRealmName", function() return "" end)
	_G.GetLootSourceInfo = nil
	MOCK.Fire("PLAYER_LOGIN")
	check(h.realm == "empty" and h.missing and h.missing[1] == "GetLootSourceInfo", "realm / missing: " .. tostring(h.realm))
	-- GUIDs found unstable stay distrusted on the next login with the same build; a new build starts again
	h.guid.changed = 2
	MOCK.Fire("PLAYER_LOGIN")
	check(not ns.GuidTrust.stable, "unstable GUIDs trusted again after a reload")
	stub("GetBuildInfo", function() return "1.16.2", "12399" end)
	MOCK.Fire("PLAYER_LOGIN")
	check(EverlookDBData.health.build == "1.16.2.12399" and EverlookDBData.health.guid.changed == 0, "counts carried into a new build")
	check(ns.GuidTrust.counts == EverlookDBData.health.guid, "the new counts are not the ones counted")
	unstubAll()
	resetTrust()
end)

step("quest item sparkles: on by default, kept on after a preset, the outline mode given back when turned off", function()
	-- a game with the outline CVars at High and no loot effect; SetCVar fires CVAR_UPDATE like the game
	local cv = { graphicsOutlineMode = "2", RAIDgraphicsOutlineMode = "1", outlineModeShowLootEffectWhenDisabled = "0" }
	local sets = 0
	stub("C_CVar", {
		GetCVar = function(n) return cv[n] end,
		SetCVar = function(n, v) sets = sets + 1; cv[n] = tostring(v); MOCK.Fire("CVAR_UPDATE", n, tostring(v)); return true end,
	})
	local s = EverlookDBSettings
	s.questSparkles, s.sparkleOutline = nil, nil
	ns.InitSettings(EverlookDBData)
	check(s.questSparkles == true, "not on by default")
	MOCK.Fire("PLAYER_LOGIN")
	runTimers(3)
	check(cv.graphicsOutlineMode == "0" and cv.RAIDgraphicsOutlineMode == "0" and cv.outlineModeShowLootEffectWhenDisabled == "1",
		"not applied at login: " .. cv.graphicsOutlineMode .. cv.outlineModeShowLootEffectWhenDisabled)
	check(ns.SparklesActive(), "not active")
	check(s.sparkleOutline.graphicsOutlineMode == "2" and s.sparkleOutline.RAIDgraphicsOutlineMode == "1", "old outline modes not kept")
	-- nothing is set when it is already right, and our own changes queue nothing
	MOCK.timers = {}
	sets = 0
	ns.SparklesApply()
	check(sets == 0, "set CVars that were already right")
	ns.SetSparkles(true)
	check(#MOCK.timers == 0, "our own CVar changes queued a re-apply")
	-- a graphics preset sets both back (as the game does, without our SetCVar): applied again a moment later,
	-- and the preset's outline mode is the one to give back
	cv.graphicsOutlineMode, cv.outlineModeShowLootEffectWhenDisabled = "1", "0"
	MOCK.Fire("CVAR_UPDATE", "graphicsOutlineMode", "1")
	MOCK.Fire("CVAR_UPDATE", "outlineModeShowLootEffectWhenDisabled", "0")
	check(#MOCK.timers == 1, "a preset should queue exactly one re-apply, got " .. #MOCK.timers)
	runTimers(1)
	check(cv.graphicsOutlineMode == "0" and cv.outlineModeShowLootEffectWhenDisabled == "1", "not applied after a preset")
	check(s.sparkleOutline.graphicsOutlineMode == "1", "the preset's outline mode not kept")
	cv.outlineModeShowLootEffectWhenDisabled = "0"
	MOCK.Fire("GX_RESTARTED")
	runTimers(1)
	check(ns.SparklesActive(), "lost after a graphics restart")
	-- off from chat: outline modes back, loot effect off, and it stays off after a preset
	SlashCmdList.EVERLOOKDB("sparkles off")
	check(s.questSparkles == false, "setting not off")
	check(cv.graphicsOutlineMode == "1" and cv.RAIDgraphicsOutlineMode == "1" and cv.outlineModeShowLootEffectWhenDisabled == "0",
		"not restored: " .. cv.graphicsOutlineMode .. cv.RAIDgraphicsOutlineMode .. cv.outlineModeShowLootEffectWhenDisabled)
	check(s.sparkleOutline == nil, "restore values left behind")
	cv.graphicsOutlineMode = "0"
	MOCK.Fire("CVAR_UPDATE", "graphicsOutlineMode", "0")
	runTimers(1)
	check(cv.outlineModeShowLootEffectWhenDisabled == "0", "applied while off")
	-- with no kept value the outline mode comes back as High
	SlashCmdList.EVERLOOKDB("set sparkles on")
	check(s.questSparkles == true and cv.outlineModeShowLootEffectWhenDisabled == "1", "on again")
	s.sparkleOutline = nil
	SlashCmdList.EVERLOOKDB("sparkles toggle")
	check(s.questSparkles == false and cv.graphicsOutlineMode == "2", "outline not High when nothing was kept: " .. cv.graphicsOutlineMode)
	-- a client without these CVars (or whose CVar API throws): nothing breaks
	stub("C_CVar", { GetCVar = function() error("no such cvar") end, SetCVar = function() error("nope") end })
	SlashCmdList.EVERLOOKDB("sparkles on")
	check(ns.SparklesApply() == false and not ns.SparklesActive(), "a missing CVar counted as applied")
	SlashCmdList.EVERLOOKDB("sparkles off")
	unstubAll()
	s.questSparkles = true
	check(not hasText(s, "Creature-") and not hasText(s, "Player-"), "a GUID in the settings")
end)

---------------------------------------------------------------------------------------------------
-- Dungeons: the game hides which NPC a unit is (secret GUIDs, names and nameplate tokens)

-- In a dungeon: secret nameplate tokens (the game throws when one is passed back), a target whose GUID and name
-- are hidden, and no zone map. target: { dead, level, class, name (nil = hidden) }
local function dungeonWorld(target)
	local function noSecret(name, fn)
		stub(name, function(u, ...)
			if MOCK.isSecret(u) then error(name .. ": secret unit token") end
			return fn(u, ...)
		end)
	end
	local tok = MOCK.Secret("nameplate1")
	stub("C_NamePlate", { GetNamePlates = function() return { { namePlateUnitToken = tok } } end })
	stub("GetInstanceInfo", function() return "Krol'dok Stronghold", "party", 1, "Normal", 5, 0, false, 3039 end)
	stub("C_Map", { GetBestMapForUnit = function() return nil end, GetPlayerMapPosition = function() return nil end })
	local isT = function(u) return target and (u == "target" or u == "mouseover") end
	noSecret("CheckInteractDistance", function() return false end)
	noSecret("UnitExists", function(u) return isT(u) and true or false end)
	noSecret("UnitIsPlayer", function() return false end)
	noSecret("UnitPlayerControlled", function() return false end)
	noSecret("UnitIsDead", function(u) return isT(u) and target.dead or false end)
	noSecret("UnitGUID", function(u) if isT(u) then return MOCK.Secret("Creature-0-1-2-3-258964-0000AA0001") end end)
	noSecret("UnitName", function(u) if isT(u) then return target.name or MOCK.Secret("Nar'gurk") end end)
	noSecret("UnitLevel", function(u) if isT(u) then return target.level end end)
	noSecret("UnitClassification", function(u) if isT(u) then return target.class end end)
	noSecret("UnitCreatureType", function(u) if isT(u) then return MOCK.Secret("Humanoid") end end)
	noSecret("UnitCreatureFamily", function() return nil end)
	noSecret("UnitHealthMax", function() return 100 end)
	noSecret("UnitReaction", function() return 2 end)
end

step("dungeons: secret nameplate tokens and GUIDs throw nothing and save nothing wrong", function()
	resetTrust()
	dungeonWorld({ dead = false, level = 36, class = "elite" })
	local errors = EverlookDBData.health.errors
	EverlookDBData.npc[258964] = nil
	tick(5)
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	MOCK.Fire("UPDATE_MOUSEOVER_UNIT")
	MOCK.Fire("PLAYER_REGEN_ENABLED")
	check(EverlookDBData.health.errors == errors, "an API threw: " .. EverlookDBData.health.errors - errors)
	check(EverlookDBData.npc[258964] == nil, "a unit we can't tell was saved")
	unstubAll()
end)

step("dungeons: a looted corpse gets its dungeon, level and classification; the loot its dungeon", function()
	resetTrust()
	dungeonWorld({ dead = true, level = 37, class = "elite" })
	EverlookDBData.npc[258964], EverlookDBData.loot["u:258964"], EverlookDBData.inst = nil, nil, nil
	openLoot({ ["Creature-0-1-2-3-258964-0000AA0001"] = { 275006, 267104 } })
	local n, l = EverlookDBData.npc[258964], EverlookDBData.loot["u:258964"]
	check(n and n.zi and n.zi[3039] == 1, "the NPC's dungeon")
	check(n.lo == 37 and n.hi == 37 and n.class == "elite" and n.name == nil and n.type == nil, "level / class / hidden name: "
		.. tostring(n.lo) .. " " .. tostring(n.class) .. " " .. tostring(n.name))
	check(n.p and n.p[3039] and n.p[3039].n == 1, "the sighting in the dungeon")
	check(l and l.n == 1 and l.i[275006] and l.zi and l.zi[3039] == 1, "the loot's dungeon")
	local i = EverlookDBData.inst and EverlookDBData.inst[3039]
	check(i and i.name == "Krol'dok Stronghold" and i.type == "party" and i.d[1] == 1, "the dungeon's name and kind")
	-- a boss (level -1) with a readable name
	unstubAll()
	dungeonWorld({ dead = true, level = -1, class = "elite", name = "Nar'gurk" })
	MOCK.time = MOCK.time + 60
	openLoot({ ["Creature-0-1-2-3-258964-0000AA0002"] = { 275006 } })
	check(n.boss == 1 and n.name == "Nar'gurk" and n.lo == 37 and l.n == 2 and l.zi[3039] == 2, "the boss: " .. tostring(n.boss))
	unstubAll()
end)

step("dungeons: a dead unit that isn't the corpse, or two corpses at once, give nothing", function()
	resetTrust()
	-- the dead target's name is another NPC's: it is not this corpse
	dungeonWorld({ dead = true, level = 30, class = "normal", name = "Someone Else" })
	EverlookDBData.npc[262065] = { name = "Krol'dok Brute" }
	openLoot({ ["Creature-0-1-2-3-262065-0000AA0003"] = { 2589 } })
	local n = EverlookDBData.npc[262065]
	check(n.lo == nil and n.class == nil and n.name == "Krol'dok Brute" and n.zi[3039] == 1, "another unit's level taken")
	-- two corpses in one loot window (area loot): no unit to tie them to
	unstubAll()
	dungeonWorld({ dead = true, level = 30, class = "normal" })
	EverlookDBData.npc[262066], EverlookDBData.npc[262067] = nil, nil
	MOCK.time = MOCK.time + 60
	openLoot({ ["Creature-0-1-2-3-262066-0000AA0004"] = { 2589 }, ["Creature-0-1-2-3-262067-0000AA0005"] = { 2592 } })
	check(EverlookDBData.npc[262066].lo == nil and EverlookDBData.npc[262067].lo == nil, "area loot took a level")
	check(EverlookDBData.npc[262066].zi[3039] == 1 and EverlookDBData.npc[262067].zi[3039] == 1, "dungeon lost in area loot")
	-- a living target is not a corpse
	unstubAll()
	dungeonWorld({ dead = false, level = 30, class = "normal" })
	EverlookDBData.npc[262068] = nil
	MOCK.time = MOCK.time + 60
	openLoot({ ["Creature-0-1-2-3-262068-0000AA0006"] = { 2589 } })
	check(EverlookDBData.npc[262068].lo == nil, "a living unit's level taken")
	unstubAll()
end)

step("positions: within about 28 yards only an approximate spot, kept apart from exact ones", function()
	resetTrust()
	nearWorld({ "Creature-0-1-2-3-4001-0000AB0001" })
	stub("CheckInteractDistance", function(_, i) return i == 4 end)
	EverlookDBData.npc[4001] = nil
	tick(5)
	local n = EverlookDBData.npc[4001]
	check(n and n.pa and n.pa[1429] and n.pa[1429]["400:600"] == 1, "approximate spot: " .. tostring(n and n.pa))
	check(n.p == nil, "an approximate spot saved as exact")
	-- once an exact spot is known on this map, no more approximate ones there
	stub("CheckInteractDistance", function() return true end)
	tick(1)
	check(n.p[1429]["400:600"] == 1, "exact spot")
	unstubAll()
	n.pa = nil
	nearWorld({ "Creature-0-1-2-3-4001-0000AB0002" })
	stub("CheckInteractDistance", function(_, i) return i == 4 end)
	tick(3)
	check(n.pa == nil, "approximate spot next to an exact one")
	unstubAll()
end)

step("health: an API that throws is counted by its name, never more than that", function()
	local h = EverlookDBData.health
	h.errs = nil
	nearWorld({ "Creature-0-1-2-3-4002-0000AB0003" })
	stub("CheckInteractDistance", function() error("blocked") end)
	tick(2)
	check(h.errs and h.errs.CheckInteractDistance and h.errs.CheckInteractDistance >= 2, "error not named")
	for k in pairs(h.errs) do check(type(k) == "string" and #k < 60, "a strange error name") end
	unstubAll()
end)

step("titles: the \"Level ??\" line of a creature far above you is not a title", function()
	nearWorld({ "Creature-0-1-2-3-7032-0000AB0009" })
	stub("C_TooltipInfo", { GetUnit = function() return { lines = { { leftText = "Greater Obsidian Elemental" }, { leftText = "Level ??" } } } end })
	EverlookDBData.npc[7032] = nil
	tick(1)
	check(EverlookDBData.npc[7032] and EverlookDBData.npc[7032].title == nil, "title: " .. tostring(EverlookDBData.npc[7032] and EverlookDBData.npc[7032].title))
	unstubAll()
end)

-- Robustness steps (tests/robust.lua) share this file's helpers
do
	local chunk = assert(loadfile(ROOT .. "/tests/robust.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, tick = tick,
		runTimers = runTimers, openLoot = openLoot, nearWorld = nearWorld, dungeonWorld = dungeonWorld,
		resetTrust = resetTrust, hasText = hasText, ns = ns },
		{ __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end

-- Places, quest givers and takers, trainers (tests/places.lua)
do
	local chunk = assert(loadfile(ROOT .. "/tests/places.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, tick = tick,
		runTimers = runTimers, nearWorld = nearWorld, resetTrust = resetTrust, ns = ns },
		{ __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end

-- The dungeon loot browser (tests/loot.lua)
do
	local chunk = assert(loadfile(ROOT .. "/tests/loot.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, ns = ns },
		{ __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end

-- The way through a dungeon's quests, its map and pins (tests/dungeons.lua)
do
	assert(loadfile(ROOT .. "/tests/zones.lua"))()
	local chunk = assert(loadfile(ROOT .. "/tests/dungeons.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, ns = ns },
		{ __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end

-- Reputation (tests/rep.lua)
do
	local chunk = assert(loadfile(ROOT .. "/tests/rep.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, runTimers = runTimers,
		hasText = hasText, ns = ns }, { __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end
-- Boss kills and their Reals (tests/boss.lua)
do
	local chunk = assert(loadfile(ROOT .. "/tests/boss.lua"))
	setfenv(chunk, setmetatable({ step = step, check = check, stub = stub, unstubAll = unstubAll, runTimers = runTimers,
		hasText = hasText, ns = ns }, { __index = _G, __newindex = function(_, k, v) _G[k] = v end }))
	chunk()
end

step("last saved: every logout or reload, not only Save now", function()
	EverlookDBSettings.lastSave = os.time() - 10 * 86400
	MOCK.Fire("PLAYER_LOGOUT")
	check(os.time() - EverlookDBSettings.lastSave <= 5, "last save not stamped at logout")
	check(EverlookDBData.lastSave == nil, "the stamp went into the data")
	MOCK.time = MOCK.time + 1  -- (the status is counted once per frame)
	check(ns.Status().lastSave == EverlookDBSettings.lastSave, "status shows another time")
end)

step("seen: login and logout note when and in which region the game last wrote the file", function()
	-- the mock has no region API: the time is noted, the region left out
	MOCK.Fire("PLAYER_LOGOUT")
	local s = EverlookDBData.seen
	check(type(s) == "table" and type(s.at) == "number" and os.time() - s.at <= 5, "seen.at: " .. tostring(s and s.at))
	check(s.region == nil, "region without an API: " .. tostring(s.region))
	-- the region's name when the game gives it
	stub("GetCurrentRegionName", function() return "EU" end)
	ns.NoteSeen()
	check(EverlookDBData.seen.region == "EU", "name: " .. tostring(EverlookDBData.seen.region))
	-- only its number: mapped; an unknown one or a name that isn't one is left out
	stub("GetCurrentRegionName", function() return "" end)
	stub("GetCurrentRegion", function() return 1 end)
	ns.NoteSeen()
	check(EverlookDBData.seen.region == "US", "number: " .. tostring(EverlookDBData.seen.region))
	stub("GetCurrentRegion", function() return 99 end)
	ns.NoteSeen()
	check(EverlookDBData.seen.region == nil, "unknown number: " .. tostring(EverlookDBData.seen.region))
	-- an API that throws costs nothing but the region
	stub("GetCurrentRegionName", function() error("no") end)
	stub("GetCurrentRegion", function() error("no") end)
	MOCK.Fire("PLAYER_LOGOUT")
	check(EverlookDBData.seen.region == nil and type(EverlookDBData.seen.at) == "number", "after errors")
	unstubAll()
end)

step("no Lua errors reported", function()
	print("health.log at the end:")
	for _, l in ipairs(EverlookDBData.health.log or {}) do print("    " .. l) end
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
end)

print(("\n%d passed, %d failed"):format(passes, #failures))
return #failures
