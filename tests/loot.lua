-- The dungeon loot browser (Loot.lua, LootData.lua): the data is whole, the window opens on /edb loot and lists a
-- dungeon's bosses and drops, search and filters work, the class rules hold, clicks link and try on, and item
-- tooltips say where an item drops. Shares run.lua's helpers.
local D, L = ns.LootData, ns.Loot

step("loot data: every dungeon has bosses, every drop row parses and names an item in the data", function()
	check(type(D) == "table" and type(L) == "table", "Loot.lua or LootData.lua not loaded")
	check(#D.instances >= 30, "only " .. #D.instances .. " dungeons and raids")
	check(type(D.credit) == "string" and D.credit:find("ForeverDB.net", 1, true), "ForeverDB's credit line missing")
	local rows, kinds = 0, {}
	for _, inst in ipairs(D.instances) do
		check(type(inst.name) == "string" and (inst.kind == "d" or inst.kind == "r"), "instance shape: " .. tostring(inst.name))
		check(type(inst.map) == "number", "no map for " .. inst.name)
		for _, b in ipairs(inst.bosses) do
			check(type(b[1]) == "string" and type(b[2]) == "number" and b[2] > 0, "boss shape in " .. inst.name)
			for _, r in ipairs(L.BossRows(inst, b)) do
				rows = rows + 1
				kinds[r.src] = true
				check(L.Item(r.id), "no item " .. r.id .. " (" .. b[1] .. ")")
				check(r.src ~= "p" or (r.n and r.n > 0 and r.drops and r.drops > 0), "players' row without its sample")
				check(r.chance == nil or (r.chance > 0 and r.chance <= 1), "chance out of range")
			end
		end
		for _, r in ipairs(L.BossRows(inst)) do
			check(L.Item(r.id) and r.npc, "trash row " .. r.id .. " in " .. inst.name)
		end
	end
	check(rows > 1500, "only " .. rows .. " boss drops")
	for _, k in ipairs({ "p", "f", "e", "a" }) do check(kinds[k], "no drops from source " .. k) end
	local it = L.Item(5191)
	check(it and it.name == "Cruel Barb" and it.q == 3 and it.inv == 13, "Cruel Barb: " .. tostring(it and it.name))
end)

step("loot words: chances, estimates, small samples and slots read as players say them", function()
	check(L.ChanceText({ src = "p", chance = 0.1234, drops = 44, n = 360 }) == "12%", "players' chance")
	check(L.ChanceText({ src = "p", chance = 0.5, drops = 2, n = 4 }) == "2 of 4", "small sample")
	check(L.ChanceText({ src = "e", chance = 0.025 }) == "~2.5%", "estimate: " .. L.ChanceText({ src = "e", chance = 0.025 }))
	check(L.ChanceText({ src = "f", chance = 0.003 }) == "0.3%", "small chance")
	check(L.ChanceText({ src = "a" }) == "?", "unknown chance")
	check(L.ChanceNote({ src = "p", drops = 1, n = 3 }):find("Too few", 1, true), "small sample note")
	check(L.Describe({ inv = 1, cls = 4, sub = 4, ilvl = 52, req = 47 }):find("Plate", 1, true), "describe plate head")
end)

step("loot class rules: armor type, weapons, shields and class-only items", function()
	local plate = { cls = 4, sub = 4, inv = 5, classes = -1 }
	local cloak = { cls = 4, sub = 1, inv = 16, classes = -1 }
	local wand = { cls = 2, sub = 19, inv = 26, classes = -1 }
	local shield = { cls = 4, sub = 6, inv = 14, classes = -1 }
	local mageOnly = { cls = 4, sub = 1, inv = 1, classes = 128 }
	check(L.Usable(plate, "WARRIOR", 1) and not L.Usable(plate, "MAGE", 8), "plate")
	check(L.Usable(cloak, "WARRIOR", 1) and L.Usable(cloak, "MAGE", 8), "cloaks are for everyone")
	check(L.Usable(wand, "PRIEST", 5) and not L.Usable(wand, "ROGUE", 4), "wands")
	check(L.Usable(shield, "SHAMAN", 7) and not L.Usable(shield, "DRUID", 11), "shields")
	check(L.Usable(mageOnly, "MAGE", 8) and not L.Usable(mageOnly, "PRIEST", 5), "class mask")
	check(L.Passes({ cls = 9, sub = 1, inv = 0 }, { slot = "recipe" }) and not L.Passes(plate, { slot = "recipe" }), "recipes slot")
	check(L.Passes(plate, { slot = "chest", armor = 4 }) and not L.Passes(plate, { armor = 2 }), "slot and armor")
end)

step("/edb loot opens the browser on a dungeon, its bosses and drops; search and filters narrow it", function()
	MOCK.log = {}
	SlashCmdList.EVERLOOKDB("loot")
	local w = EverlookDBLootWindow
	check(w and w:IsShown() and L.IsShown(), "window not shown")
	check(type(EverlookDBSettings.loot) == "table" and EverlookDBSettings.loot.instance, "no instance chosen")
	check(EverlookDBData.loot == nil or EverlookDBData.lootBrowser == nil, "browser state in the uploaded data")
	-- Deadmines, Edwin VanCleef
	local dm
	for i, inst in ipairs(D.instances) do if inst.name == "Deadmines" then dm = inst end end
	check(dm, "no Deadmines")
	EverlookDBSettings.loot.instance, EverlookDBSettings.loot.boss = dm.id, #dm.bosses
	L.Refresh()
	local hits = L.Search("cruel barb", {}, 50)
	check(#hits >= 1 and hits[1].inst.name == "Deadmines" and hits[1].boss == "Edwin VanCleef", "search by item")
	local boss = L.Search("vancleef", {}, 200)
	check(#boss >= 5, "search by boss name: " .. #boss)
	check(#L.Search("vancleef", { slot = "onehand" }, 200) < #boss, "slot filter doesn't narrow the search")
	-- stats, kinds, dungeon nicknames, a level cap
	local agi = L.Search("agility", {}, 500)
	check(#agi > 5, "search by stat: " .. #agi)
	for i = 2, #agi do
		check((L.Item(agi[i - 1].row.id).stats.agi or 0) >= (L.Item(agi[i].row.id).stats.agi or 0), "stat search: most agility first")
	end
	for _, e in ipairs(L.Search("staff", {}, 500)) do
		local it = L.Item(e.row.id)
		check(it.cls == 2 and it.sub == 10, "a staff search found " .. it.name)
	end
	for _, e in ipairs(L.Search("dm", {}, 500)) do check(e.inst.name == "Deadmines", "dm found " .. e.inst.name) end
	check(#L.Search("dm", {}, 500) >= #boss, "the dm nickname")
	for _, e in ipairs(L.Search("ring <25", {}, 500)) do
		local it = L.Item(e.row.id)
		check(it.inv == 11 and it.req <= 25, "ring <25 found " .. it.name)
	end
	check(#L.Search("spell power", {}, 500) > 0, "two-word stat")
	check(L.Describe(L.Item(agi[1].row.id)):find("Agi", 1, true), "the row shows the stats")
	w.search:SetText("barb")
	w.search:GetScript("OnTextChanged")(w.search)
	check(w.itemsTitle:GetText():find("barb", 1, true), "search title: " .. tostring(w.itemsTitle:GetText()))
	SlashCmdList.EVERLOOKDB("loot")
	check(not L.IsShown() and not EverlookDBMainWindow:IsShown(), "/edb loot doesn't close it again")
	SlashCmdList.EVERLOOKDB("loot vancleef")
	check(L.IsShown() and w.search:GetText() == "vancleef", "/edb loot <words> doesn't search")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	EverlookDBMainWindow:Hide()
end)

step("never hostage in a search: Esc and the x in the box go back to the dungeon you were on; the Loot tab too", function()
	local UI = LibStub("EverlookUI-1")
	local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
	SlashCmdList.EVERLOOKDB("loot")
	local w, m = EverlookDBLootWindow, EverlookDBMainWindow
	local dm
	for _, inst in ipairs(D.instances) do if inst.name == "Deadmines" then dm = inst end end
	local s = EverlookDBSettings.loot
	s.instance, s.boss = dm.id, #dm.bosses
	w.search:SetText("")
	w.search:GetScript("OnTextChanged")(w.search)
	local bossTitle = w.itemsTitle:GetText()
	eq(bossTitle, "Edwin VanCleef", "on the boss")
	check(not w.searchClear:IsShown(), "no x in an empty box")
	check(not w.foot:GetText():find("Esc", 1, true), "no Esc hint outside a search")
	local function type_(text)
		w.search:SetText(text)
		w.search:GetScript("OnTextChanged")(w.search)
	end
	-- typed, then Enter (the box lets go): the results stay; Esc on the window ends the search, it doesn't close /edb
	type_("ring")
	w.search:GetScript("OnEnterPressed")(w.search)
	check(w.itemsTitle:GetText():find("Search: ring", 1, true), "searching")
	check(w.searchClear:IsShown(), "an x to clear the search")
	check(w.foot:GetText():find("Esc", 1, true), "the way out is said on screen: " .. w.foot:GetText())
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown(), "Esc during a search doesn't close the window")
	eq(w.search:GetText(), "", "it clears the search")
	w.search:GetScript("OnTextChanged")(w.search) -- (the game runs this when the text changes)
	eq(w.itemsTitle:GetText(), bossTitle, "back on the boss you were on")
	eq(s.boss, #dm.bosses, "the boss chosen is untouched")
	check(not w.searchClear:IsShown() and not w.foot:GetText():find("Esc", 1, true), "the x and the hint are gone")
	-- the x
	type_("ring")
	w.searchClear:GetScript("OnClick")(w.searchClear)
	eq(w.search:GetText(), "", "the x clears the search")
	w.search:GetScript("OnTextChanged")(w.search)
	eq(w.itemsTitle:GetText(), bossTitle, "the x: back on the boss")
	-- Esc while typing: an open filter list first, then the text, then the focus
	type_("ring")
	local armor
	UI.OpenPopup(w.mine, L.ARMORS, "any", function(v) armor = v end)
	w.search:GetScript("OnEscapePressed")(w.search)
	check(not UI.IsPopupShown() and w.search:GetText() == "ring", "Esc closes the open list and keeps the search")
	w.search:GetScript("OnEscapePressed")(w.search)
	eq(w.search:GetText(), "", "then it clears the search")
	w.search:GetScript("OnTextChanged")(w.search)
	eq(armor, nil, "nothing was picked")
	-- a search started from the Quests view: clearing it goes back to the quests; the Loot tab goes to the loot
	s.boss = "quests"
	type_("ring")
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown() and w.search:GetText() == "", "Esc ends the search")
	eq(s.boss, "quests", "and leaves you on the Quests view you were on") -- (not drawn here: the next step sets up its map)
	type_("ring")
	w.tabLoot:GetScript("OnClick")(w.tabLoot)
	eq(w.search:GetText(), "", "the Loot tab leaves the search")
	w.search:GetScript("OnTextChanged")(w.search)
	check(s.boss == 0 and w.tabLoot.active and w.itemsTitle:GetText() == "Deadmines", "and shows the dungeon's loot: " .. tostring(w.itemsTitle:GetText()))
	-- with nothing to leave, Esc closes the window
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(not m:IsShown(), "Esc closes /edb")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
end)

step("dungeon quests: Deadmines has a Quests entry with a count; its view lists each quest's state, giver and a Map button", function()
	local DQ, DD = ns.DungeonQuests, ns.DungeonData
	check(DQ and DD and #DD.dungeons >= 30, "Dungeons.lua or DungeonQuests.lua not loaded")
	local dm
	for _, inst in ipairs(D.instances) do if inst.name == "Deadmines" then dm = inst end end
	local d = DQ.ForInstance(dm.name)
	check(d and #d.chains >= 3, "no quest dungeon for Deadmines")
	-- a fresh level 20 Alliance warrior: nothing done; Horde-only chains are left out
	local fresh = { side = 1, class = "WARRIOR", level = 20, done = function() return false end, inLog = function() return false end, ready = function() return false end }
	local todo, done, total = DQ.Plan(d, fresh)
	check(total >= 3 and done == 0 and #todo >= 3, ("plan: %d todo, %d of %d"):format(#todo, done, total))
	for _, t in ipairs(todo) do
		check(t.state == "get" or t.state == "later", "a fresh character's state: " .. t.state)
		local q = DD.quests[t.id]
		check(q and (q[3] == 0 or q[3] == 1), "a Horde quest for an Alliance character: " .. t.id)
		check(t.step >= 1 and t.step <= t.steps, "step out of range")
	end
	check(DQ.Open(todo) >= 1, "nothing to pick up at 20")
	-- the first step in the log and finished: Turn in, first
	local first = todo[1].id
	local inLog = { side = 1, class = "WARRIOR", level = 20, done = fresh.done, inLog = function(id) return id == first end, ready = function(id) return id == first end }
	local t2 = DQ.Plan(d, inLog)
	check(t2[1].id == first and t2[1].state == "ready", "a quest ready to turn in isn't first")
	-- every chain done: nothing to do
	local all = { side = 1, class = "WARRIOR", level = 60, done = function() return true end, inLog = fresh.inLog, ready = fresh.ready }
	local t3, d3, n3 = DQ.Plan(d, all)
	check(#t3 == 0 and d3 == n3, "all done")

	-- in the window: the middle column has Quests with a count; choosing it fills the right pane
	stub("UnitLevel", function() return 20 end)
	stub("UnitFactionGroup", function() return "Alliance" end)
	local waypoint
	stub("C_Map", setmetatable({ SetUserWaypoint = function(p) waypoint = p end, CanSetUserWaypointOnMap = function() return true end,
		GetMapInfo = function(id) return { name = "Westfall", mapType = 3 } end }, { __index = C_Map }))
	stub("UiMapPoint", { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end })
	EverlookDBSettings.loot.instance, EverlookDBSettings.loot.boss = dm.id, 0
	L.Open()
	local w = EverlookDBLootWindow
	-- the right pane's tabs: Loot | Quests (with how many to do now), the same tab strip as an addon's page in the home
	local qtab = w.tabQuests
	local count = tonumber(((qtab.value:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
	check(qtab:IsShown() and qtab.label:GetText() == "Quests" and count and count >= 1, "no Quests tab with a count: " .. tostring(qtab.value:GetText()))
	check(w.tabLoot.active and not qtab.active, "Loot is the lit tab")
	for i = 1, w.bosses.used do check(w.bosses.rows[i].text:GetText() ~= "Quests", "Quests is a tab, not a boss row") end
	qtab:GetScript("OnClick")(qtab, "LeftButton")
	check(EverlookDBSettings.loot.boss == "quests", "Quests not chosen: " .. tostring(EverlookDBSettings.loot.boss))
	check(qtab.active and not w.tabLoot.active, "the Quests tab is lit")
	check(w.itemsTitle:GetText() == "Deadmines", "title: " .. tostring(w.itemsTitle:GetText()))
	check(w.itemsSub:GetText():find("^0 of %d+ done"), "sub: " .. tostring(w.itemsSub:GetText()))
	local states, pin, giverLine = {}, nil, nil
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		if r.right:GetText() ~= "" then states[r.right:GetText()] = true end
		if (r.sub:GetText() or ""):find("^from ") then giverLine = r.sub:GetText() end
		if r.pin and r.pin:IsShown() and not pin then pin = r.pin end
	end
	check(states["Pick up"], "no Pick up state")
	check(giverLine and giverLine:find(", Westfall %d"), "no giver and where: " .. tostring(giverLine))
	check(pin, "no Map button")
	pin:GetScript("OnClick")(pin)
	check(waypoint and waypoint.map, "the Map button didn't pin")
	-- a click on a quest card unfolds the whole quest under it; a second click folds it
	local card
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		if r.right:GetText() == "Pick up" and not card then card = r end
	end
	local before = w.items.used
	card:GetScript("OnClick")(card, "LeftButton")
	local detail
	for i = 1, w.items.used do
		local tx = w.items.rows[i].text:GetText() or ""
		if tx:find("Starts", 1, true) or tx:find("What to do", 1, true) then detail = tx end
	end
	check(w.items.used == before + 1 and detail, "no unfolded quest: " .. tostring(detail))
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		if r.right:GetText() == "Pick up" then r:GetScript("OnClick")(r, "LeftButton") break end
	end
	check(w.items.used == before, "it didn't fold again")
	-- a quest done and in your log: Turn in, to whom, a Map to them and a Show button
	local QL = C_QuestLog
	local readyId
	for _, t in ipairs(todo) do if DD.quests[t.id].to then readyId = t.id break end end
	stub("C_QuestLog", setmetatable({ IsOnQuest = function(id) return id == readyId end,
		GetLogIndexForQuestID = function(id) return id == readyId and 1 or nil end,
		IsComplete = function(id) return id == readyId end, ReadyForTurnIn = function(id) return id == readyId end,
		GetQuestObjectives = function() return {} end }, { __index = QL }))
	L.Refresh()
	local turnIn
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		if r.right:GetText() == "Turn in" then turnIn = r end
	end
	check(turnIn, "no Turn in row for quest " .. tostring(readyId))
	if turnIn then
		check(turnIn.sub:GetText():find("Done: turn it in to ", 1, true), "turn-in line: " .. tostring(turnIn.sub:GetText()))
		check(turnIn.show and turnIn.show:IsShown(), "no Show button")
		check(turnIn.pin and turnIn.pin:IsShown(), "no Map to the turn-in")
	end
	-- choosing All loot leaves the quests view
	EverlookDBSettings.loot.boss = 0
	L.Refresh()
	check(w.tabLoot.active and not w.tabQuests.active, "still on quests")
	w.tabQuests:GetScript("OnClick")(w.tabQuests, "LeftButton")
	w.tabLoot:GetScript("OnClick")(w.tabLoot, "LeftButton")
	check(EverlookDBSettings.loot.boss == 0 and w.tabLoot.active, "the Loot tab goes back to all loot")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	unstubAll()
	EverlookDBMainWindow:Hide()
end)

step("loot clicks: shift links the game's own link in chat, ctrl tries it on", function()
	local linked, dressed
	stub("GetItemInfo", function(id) return "Cruel Barb", "|cff0070dd|Hitem:" .. id .. "::::::::60:::::|h[Cruel Barb]|h|r" end)
	stub("C_Item", nil)
	stub("ChatEdit_InsertLink", function(l) linked = l return true end)
	stub("DressUpItemLink", function(l) dressed = l end)
	MOCK.mods.shift = true
	check(L.Click(5191) and linked and linked:find("item:5191", 1, true), "shift-click didn't link")
	MOCK.mods.shift = false
	stub("IsControlKeyDown", function() return true end)
	check(L.Click(5191) and dressed and dressed:find("item:5191", 1, true), "ctrl-click didn't try it on")
	stub("IsControlKeyDown", function() return false end)
	check(not L.Click(5191), "a plain click did something")
	unstubAll()
end)

step("loot tooltips: an item's tooltip says where it drops; the setting turns it off", function()
	local lines = {}
	local tip = { AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. " " .. b end, AddLine = function(_, a) lines[#lines + 1] = a end }
	L.AddWhere(tip, 5191)
	check(#lines >= 1 and lines[1]:find("Edwin VanCleef, Deadmines", 1, true), "where line: " .. tostring(lines[1]))
	lines = {}
	SlashCmdList.EVERLOOKDB("loottooltip off")
	check(EverlookDBSettings.lootTooltip == false, "setting not off")
	L.AddWhere(tip, 5191)
	check(#lines == 0, "lines with the setting off")
	SlashCmdList.EVERLOOKDB("loottooltip on")
	lines = {}
	L.AddWhere(tip, 2589) -- Linen Cloth: drops everywhere, listed nowhere
	check(#lines == 0, "a world drop got dungeon lines")
end)

step("two searches: the box over the dungeons finds a dungeon, the box over the loot searches the loot", function()
	local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
	local function named(n) for _, inst in ipairs(D.instances) do if inst.name == n then return inst end end end
	local sfk, dm = named("Shadowfang Keep"), named("Deadmines")
	check(L.MatchInstance(sfk, "sfk") and not L.MatchInstance(dm, "sfk"), "the sfk nickname")
	check(L.MatchInstance(sfk, "shadow") and L.MatchInstance(sfk, "") , "words in the name")
	check(L.MatchInstance(sfk, tostring(sfk.min)) and not L.MatchInstance(sfk, "60"), "a level")
	check(not L.MatchInstance(sfk, "raid"), "raid leaves dungeons out")
	SlashCmdList.EVERLOOKDB("loot")
	local w, m = EverlookDBLootWindow, EverlookDBMainWindow
	local function type_(box, text) box:SetText(text); box:GetScript("OnTextChanged")(box) end
	type_(w.search, "")
	type_(w.find, "sfk")
	check(w.find.clearX:IsShown(), "an x to clear the finder")
	eq(w.search:GetText(), "", "the finder leaves the loot search alone")
	w.find:GetScript("OnEnterPressed")(w.find)
	eq(EverlookDBSettings.loot.instance, sfk.id, "Enter opens the first dungeon left")
	eq(w.itemsTitle:GetText(), sfk.name, "its loot shows")
	type_(w.find, "no such place")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	-- Esc: the finder clears, then the window may close
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown(), "Esc with a dungeon search doesn't close the window")
	eq(w.find:GetText(), "", "Esc clears the finder")
	EverlookDBMainWindow:Hide()
end)
