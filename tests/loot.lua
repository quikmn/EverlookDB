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
	check(L.ChanceText({ src = "p", chance = 0.5, drops = 2, n = 4 }) == "seen", "small sample: no counts shown")
	check(L.ChanceText({ src = "e", chance = 0.025 }) == "~2.5%", "estimate: " .. L.ChanceText({ src = "e", chance = 0.025 }))
	check(L.ChanceText({ src = "f", chance = 0.003 }) == "0.3%", "small chance")
	check(L.ChanceText({ src = "a" }) == "?", "unknown chance")
	check(L.ChanceNote({ src = "p", drops = 1, n = 3 }) == "Seen by players: it drops here. Drop chance not verified yet.", "small sample note")
	check(not L.ChanceNote({ src = "p", drops = 44, n = 360 }):find("%d"), "no counts in the note")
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
	EverlookDBSettings.loot.instance, EverlookDBSettings.loot.boss, EverlookDBSettings.loot.tab = dm.id, #dm.bosses, "loot"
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
	check(w.results:IsShown() and not w.page:IsShown(), "words that are no dungeon show as loot")
	check(w.foundTitle:GetText():find("barb", 1, true) and w.found.used >= 1, "search title: " .. tostring(w.foundTitle:GetText()))
	w.found.rows[1]:GetScript("OnClick")(w.found.rows[1], "LeftButton")
	check(w.search:GetText() == "", "a click on an item found leaves the search")
	w.search:GetScript("OnTextChanged")(w.search)
	check(w.page:IsShown() and not w.results:IsShown() and w.tabLoot.active, "and opens its dungeon's loot")
	SlashCmdList.EVERLOOKDB("loot")
	check(not L.IsShown() and not EverlookDBMainWindow:IsShown(), "/edb loot doesn't close it again")
	SlashCmdList.EVERLOOKDB("loot vancleef")
	check(L.IsShown() and w.search:GetText() == "vancleef", "/edb loot <words> doesn't search")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	EverlookDBMainWindow:Hide()
end)

step("never hostage in a search: Esc and the x in the box go back to the dungeon, the tab and the boss you were on", function()
	local UI = LibStub("EverlookUI-1")
	local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
	local dm
	for _, inst in ipairs(D.instances) do if inst.name == "Deadmines" then dm = inst end end
	local s = EverlookDBSettings.loot
	SlashCmdList.EVERLOOKDB("loot")
	local w, m = EverlookDBLootWindow, EverlookDBMainWindow
	s.instance, s.boss, s.tab = dm.id, #dm.bosses, "loot"
	local function changed(box) box:GetScript("OnTextChanged")(box) end -- (the game runs this when the text changes)
	local function type_(box, text) box:SetText(text); changed(box) end
	local function home(what)
		check(w.page:IsShown() and not w.results:IsShown(), what .. ": the dungeon is back")
		eq(w.name:GetText(), "Deadmines", what .. ": the same dungeon")
		check(w.tabLoot.active and s.tab == "loot" and s.boss == #dm.bosses, what .. ": its tab and boss too")
		check(not w.search.clearX:IsShown(), what .. ": the x is gone")
	end
	type_(w.search, "")
	home("nothing typed")
	-- typed, then Enter (the box lets go): the results stay; Esc on the window ends the search, it doesn't close /edb
	type_(w.search, "ring")
	w.search:GetScript("OnEnterPressed")(w.search)
	check(w.results:IsShown() and w.foundTitle:GetText():find("ring", 1, true), "searching")
	check(w.search.clearX:IsShown(), "an x to clear the search")
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown(), "Esc during a search doesn't close the window")
	eq(w.search:GetText(), "", "it clears the search")
	changed(w.search)
	home("Esc")
	-- the x
	type_(w.search, "ring")
	w.search.clearX:GetScript("OnClick")(w.search.clearX)
	eq(w.search:GetText(), "", "the x clears the search")
	changed(w.search)
	home("the x")
	-- Esc while typing: an open filter list first, then the text, then the focus
	type_(w.search, "ring")
	local armor
	UI.OpenPopup(w.mine, L.ARMORS, "any", function(v) armor = v end)
	w.search:GetScript("OnEscapePressed")(w.search)
	check(not UI.IsPopupShown() and w.search:GetText() == "ring", "Esc closes the open list and keeps the search")
	w.search:GetScript("OnEscapePressed")(w.search)
	eq(w.search:GetText(), "", "then it clears the search")
	changed(w.search)
	eq(armor, nil, "nothing was picked")
	-- the search inside a dungeon's loot: fewer items, and Esc shows all of it again
	s.boss = 0
	L.Refresh()
	local all = w.items.used
	type_(w.within, "staff")
	check(w.items.used < all and w.say:GetText():find("%d+ of %d+ items"), "the dungeon's own search narrows it: " .. w.say:GetText())
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown() and w.within:GetText() == "", "Esc clears that one too")
	changed(w.within)
	eq(w.items.used, all, "all of it again")
	-- with nothing to leave, Esc closes the window
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(not m:IsShown(), "Esc closes /edb")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
end)

step("dungeon quests: Deadmines' Quests tab lists the steps, the chosen quest with its rewards, and Map buttons", function()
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

	-- on the page: the Quests tab with how many to do now; its steps, the chosen quest and the Map buttons
	stub("UnitLevel", function() return 20 end)
	stub("UnitFactionGroup", function() return "Alliance" end)
	local waypoint
	stub("C_Map", setmetatable({ SetUserWaypoint = function(p) waypoint = p end, CanSetUserWaypointOnMap = function() return true end,
		GetMapInfo = function(id) return { name = "Westfall", mapType = 3 } end }, { __index = C_Map }))
	stub("UiMapPoint", { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end })
	local s = EverlookDBSettings.loot
	s.instance, s.boss, s.tab = dm.id, 0, "loot"
	L.Open()
	local w = EverlookDBLootWindow
	local function plain(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local qtab = w.tabQuests
	local count = tonumber(plain(qtab.value:GetText()))
	check(qtab:IsShown() and qtab.label:GetText() == "Quests" and count and count >= 1, "no Quests tab with a count: " .. tostring(qtab.value:GetText()))
	check(w.tabLoot.active and not qtab.active and w.lootPane:IsShown(), "Loot is the lit tab")
	qtab:GetScript("OnClick")(qtab, "LeftButton")
	check(s.tab == "quests" and qtab.active and not w.tabLoot.active, "the Quests tab is lit")
	check(w.questPane:IsShown() and not w.lootPane:IsShown() and not w.mapPane:IsShown(), "only its pane shows")
	check(w.name:GetText() == "Deadmines", "title: " .. tostring(w.name:GetText()))
	check(w.say:GetText():find("^0 of %d+ quests done"), "say: " .. tostring(w.say:GetText()))
	-- the steps: numbered, a tag that says what to do, the giver and the place, a Map button
	local function steps() local out = {} for i = 1, w.steps.used do local r = w.steps.rows[i]; if r.steps and r.card:IsShown() then out[#out + 1] = r end end return out end
	local tags, pin, giverLine = {}, nil, nil
	for _, r in ipairs(steps()) do
		tags[r.right:GetText() or ""] = true
		if (r.sub:GetText() or ""):find(", Westfall %d") then giverLine = r.sub:GetText() end
		if r.map and r.map:IsShown() and not pin then pin = r.map end
	end
	check(tags["Pick up"], "no Pick up step")
	check(giverLine, "no giver and where: " .. tostring(steps()[1] and steps()[1].sub:GetText()))
	check(pin, "no Map button")
	pin:GetScript("OnClick")(pin)
	check(waypoint and waypoint.map, "the Map button didn't pin")
	-- a click on a step shows that quest on the right, with who starts it
	local list = steps()
	local pick = list[2]
	pick:GetScript("OnClick")(pick, "LeftButton")
	check(w.step == pick.steps.act .. ":" .. pick.steps.steps[1].id, "the clicked step is the chosen one")
	local function detail() local out = {} for i = 1, w.detail.used do out[#out + 1] = plain(w.detail.rows[i].text:GetText()) end return table.concat(out, "\n") end
	check(detail():find(DQ.Title(pick.steps.steps[1].id, pick.steps.steps[1].q), 1, true), "the quest on the right: " .. detail())
	-- VanCleef's quest: what it gives, from the generated rewards
	local vc = false
	for _, r in ipairs(steps()) do
		if r.steps.steps[1].id == 166 and r.steps.act == "inside" then r:GetScript("OnClick")(r, "LeftButton"); vc = true end
	end
	check(vc, "no step for The Defias Brotherhood inside")
	check(detail():find("Pick one", 1, true) and detail():find("Staff of Westfall", 1, true), "its rewards: " .. detail())
	-- the rewards are on the Loot tab too, and a search finds them
	w.tabLoot:GetScript("OnClick")(w.tabLoot, "LeftButton")
	s.boss = "rewards"
	L.Refresh()
	local reward
	for i = 1, w.items.used do if (w.items.rows[i].text:GetText() or ""):find("Staff of Westfall", 1, true) then reward = w.items.rows[i] end end
	check(reward, "Quest rewards has no Staff of Westfall")
	local hits = L.Search("staff of westfall", {}, 10)
	check(hits[1] and hits[1].quest == 166 and hits[1].inst == dm, "the search finds a quest reward")
	-- (a click on a reward opens its quest)
	reward:GetScript("OnClick")(reward, "LeftButton")
	check(s.tab == "quests" and w.step and w.step:find(":166$"), "a click on a reward opens its quest: " .. tostring(w.step))
	-- a quest done and in your log: Turn in, to whom, a Map to them
	local QL = C_QuestLog
	local readyId
	for _, t in ipairs(todo) do if DD.quests[t.id].to and #t.finals == 0 then readyId = t.id break end end
	readyId = readyId or todo[1].id
	stub("C_QuestLog", setmetatable({ IsOnQuest = function(id) return id == readyId end,
		GetLogIndexForQuestID = function(id) return id == readyId and 1 or nil end,
		IsComplete = function(id) return id == readyId end, ReadyForTurnIn = function(id) return id == readyId end,
		GetQuestObjectives = function() return {} end }, { __index = QL }))
	qtab:GetScript("OnClick")(qtab, "LeftButton")
	local turnIn
	for _, r in ipairs(steps()) do if r.steps.act == "turnin" and r.right:GetText() == "Turn in" then turnIn = r end end
	check(turnIn and turnIn.steps.steps[1].id == readyId, "no Turn in step for quest " .. tostring(readyId))
	turnIn:GetScript("OnClick")(turnIn, "LeftButton")
	local show
	for i = 1, w.detail.used do local b = w.detail.rows[i].button; if b and b:IsShown() and b.id == readyId then show = b end end
	check(show, "no Open in quest log button")
	-- the Map tab: the inside, with the floor and its bosses
	w.tabMap:GetScript("OnClick")(w.tabMap, "LeftButton")
	check(s.tab == "map" and w.mapPane:IsShown() and not w.questPane:IsShown(), "the Map tab")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	s.tab, s.boss = "loot", 0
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

step("loot tooltips in the shared block: the best place in the short tooltip, up to 3 with Shift", function()
	local rows, more = {}, false
	local sink = {
		Line = function(_, l, v) rows[#rows + 1] = l .. " = " .. tostring(v) end,
		Text = function(_, _, s) rows[#rows + 1] = s end,
		More = function() more = true end,
	}
	L.WhereTip(sink, { tooltip = GameTooltip, id = 5191, brief = true })
	check(#rows == 1 and rows[1]:find("Drops from Edwin VanCleef, Deadmines", 1, true), "short: the best place: " .. tostring(rows[1]))
	rows = {}
	L.WhereTip(sink, { tooltip = GameTooltip, id = 5191, brief = false })
	check(#rows >= 1 and #rows <= 4, "Shift: up to 3 places and the rest as a count: " .. table.concat(rows, " | "))
	rows = {}
	L.WhereTip(sink, { tooltip = GameTooltip, id = 2589, brief = false })
	check(#rows == 0, "a world drop: nothing")
end)

step("one search: a dungeon's name narrows the list, Enter opens it, and the same words can be shown as loot", function()
	local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
	local function named(n) for _, inst in ipairs(D.instances) do if inst.name == n then return inst end end end
	local sfk, dm = named("Shadowfang Keep"), named("Deadmines")
	check(L.MatchInstance(sfk, "sfk") and not L.MatchInstance(dm, "sfk"), "the sfk nickname")
	check(L.MatchInstance(sfk, "shadow") and L.MatchInstance(sfk, "") , "words in the name")
	check(L.MatchInstance(sfk, tostring(sfk.min)) and not L.MatchInstance(sfk, "60"), "a level")
	check(not L.MatchInstance(sfk, "raid"), "raid leaves dungeons out")
	SlashCmdList.EVERLOOKDB("loot")
	local w = EverlookDBLootWindow
	local function type_(text) w.search:SetText(text); w.search:GetScript("OnTextChanged")(w.search) end
	type_("")
	local all = w.instances.used
	type_("sfk")
	check(w.instances.used < all and w.page:IsShown(), "a dungeon's name narrows the list, the page stays")
	local asLoot = w.instances.rows[1]
	eq(asLoot.text:GetText(), "Loot with these words", "the same words as loot")
	asLoot:GetScript("OnClick")(asLoot, "LeftButton")
	check(w.results:IsShown() and w.found.used > 1, "its loot, as search results")
	asLoot = w.instances.rows[1]
	eq(asLoot.text:GetText(), "Back to the dungeon", "and back")
	asLoot:GetScript("OnClick")(asLoot, "LeftButton")
	check(w.page:IsShown(), "back on the dungeon")
	w.search:GetScript("OnEnterPressed")(w.search)
	eq(EverlookDBSettings.loot.instance, sfk.id, "Enter opens the first dungeon left")
	eq(w.search:GetText(), "", "and ends the search")
	eq(w.name:GetText(), sfk.name, "it shows")
	type_("no such thing at all")
	check(w.results:IsShown() and w.found.used == 1, "nothing found is said")
	type_("")
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	EverlookDBMainWindow:Hide()
end)

step("quest rewards: every dungeon's rewards name items in the data and quests in Dungeons.lua", function()
	local n, insts = 0, 0
	for _, inst in ipairs(D.instances) do
		local rows = L.Rewards(inst)
		if #rows > 0 then insts = insts + 1 end
		for _, r in ipairs(rows) do
			n = n + 1
			check(r.src == "q" and L.Item(r.id), "no item " .. tostring(r.id) .. " in " .. inst.name)
			check(ns.DungeonData.quests[r.quest], "no quest " .. tostring(r.quest) .. " in " .. inst.name)
			check(L.ChanceText(r) == "Reward" or L.ChanceText(r):find("^Pick 1 of %d+$"), "chance: " .. L.ChanceText(r))
		end
	end
	check(insts >= 20 and n > 400, n .. " rewards in " .. insts .. " dungeons")
end)

step("Undermine Reals: what they buy, in a dungeon's Loot tab and on the vendor page; unverified numbers say so", function()
	local R = L.Reals()
	check(R and R.id == 3469 and R.cap == 165, "no Tarnished Undermine Real data")
	local rows = L.RealRows()
	check(#rows >= 30, "only " .. #rows .. " items for Reals")
	local waist
	for i, r in ipairs(rows) do
		check(L.Item(r.id) and r.n > 0 and r.vendor and r.vendor.map > 0, "row " .. tostring(r.id))
		check(i == 1 or rows[i - 1].n <= r.n, "cheapest first")
		if r.id == 272403 then waist = r end
	end
	check(waist and waist.n == 100 and waist.gold == 0, "Valiant's Waistguard: 100 Reals, no gold")
	check(R.vendors[1].name == "Pix Xizzix" and R.vendors[1].sub == "Booty Bay", "the vendor and its town")
	local ubrs, dm
	for _, inst in ipairs(D.instances) do
		if inst.name == "Upper Blackrock Spire" then ubrs = inst elseif inst.name == "Deadmines" then dm = inst end
	end
	local lo, hi = L.RealsFor(ubrs)
	check(lo and hi and lo > 0 and hi >= lo, "Upper Blackrock Spire pays Reals")
	check(L.RealsFor(dm) == nil, "the Deadmines pay none")
	check(L.RunsFor(40, 7) == "about 6 runs" and L.RunsFor(5, 7) == "about 1 run" and L.RunsFor(0, 7) == nil, "runs")
	-- the run in words: "about" until every boss is seen, and no counts of what players saw
	local R0 = D.reals
	D.reals = { dungeons = { { 1, 8, 8, 6, 8 }, { 2, 8, 9, 0, 8 }, { 3, 5, 5, 3, 3 } }, bosses = { [77] = { 1, 1, 14, 5 } } }
	check(L.RealsRunText({ id = 1 }) == "about 8 Reals a run, partly verified", "run text: " .. tostring(L.RealsRunText({ id = 1 })))
	check(L.RealsRunText({ id = 2 }) == "about 8 to 9 Reals a run, not verified yet", "none seen")
	local t3, all3 = L.RealsRunText({ id = 3 })
	check(t3 == "5 Reals a run, every boss seen by players" and all3, "all seen: " .. tostring(t3))
	local a, z, k, pl = L.RealsBoss(77)
	check(a == 1 and z == 1 and k == 14 and pl == 5 and L.RealsBoss(78) == nil, "a verified boss")
	D.reals = R0
	local was = C_CurrencyInfo
	C_CurrencyInfo = { GetCurrencyInfo = function(id) if id == 3469 then return { quantity = 60, maxQuantity = 165 } end end }
	check(L.RealsHave() == 60, "how many you have, from the game")
	-- the dungeon's Loot tab: the entry under the bosses
	SlashCmdList.EVERLOOKDB("loot")
	local w, s = EverlookDBLootWindow, EverlookDBSettings.loot
	s.instance, s.boss, s.tab, s.mine, s.slot, s.armor = ubrs.id, 0, "loot", nil, nil, nil
	L.Refresh()
	local entry
	for i = 1, w.bosses.used do if w.bosses.rows[i].text:GetText() == "Undermine Reals" then entry = w.bosses.rows[i] end end
	check(entry and tonumber(entry.right:GetText()) == #rows, "an Undermine Reals entry with its count")
	entry:GetScript("OnClick")(entry, "LeftButton")
	check(s.boss == "reals", "it is chosen")
	local texts, buyNow, runs = {}, 0, 0
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		texts[#texts + 1] = (r.text:GetText() or "") .. " | " .. (r.right:GetText() or "") .. " | " .. (r.num:GetText() or "")
		if r.num:GetText() == "Buy now" then buyNow = buyNow + 1 end
		if (r.num:GetText() or ""):find("^about %d+ runs?$") then runs = runs + 1 end
	end
	local all = table.concat(texts, "\n")
	check(all:find("This dungeon pays | " .. L.RealsRunText(ubrs), 1, true) and L.RealsRunText(ubrs):find("a run, ", 1, true), "what a run pays:\n" .. all)
	check(all:find("You have | 60 Reals (you can hold 165)", 1, true), "what you have")
	check(all:find("Not verified", 1, true), "the earn rule says it is not verified")
	check(all:find("Pix Xizzix, Undermine Trader", 1, true), "the vendor")
	check(all:find("You can buy %d+ of these for your class now%.") or all:find("Cheapest for your class: .-, %d+ Reals: about %d+ runs? here%."), "the verdict:\n" .. all)
	check(buyNow > 0 and runs > 0, "Buy now and runs: " .. buyNow .. ", " .. runs)
	check(w.say:GetText() == #rows .. " items", "count: " .. tostring(w.say:GetText()))
	for i = 1, w.items.used do
		local r = w.items.rows[i]
		if r.map and r.map:IsShown() then check(r.map.spot[2] == 1434 and r.map.spot[3] > 0, "the Map button's spot") end
	end
	-- the filters narrow it: plate only
	s.armor = 4
	L.Refresh()
	check(w.say:GetText():find("^%d+ of " .. #rows .. " items$"), "armor filter: " .. tostring(w.say:GetText()))
	s.armor = nil
	-- the vendor page, from the list on the left
	local row
	for i = 1, w.instances.used do if w.instances.rows[i].text:GetText() == "Undermine Real vendor" then row = w.instances.rows[i] end end
	check(row, "no Undermine Real vendor in the list")
	row:GetScript("OnClick")(row, "LeftButton")
	check(w.vendor:IsShown() and not w.page:IsShown(), "the vendor page shows")
	local heads = {}
	for i = 1, w.vendorList.used do heads[#heads + 1] = w.vendorList.rows[i].text:GetText() or "" end
	local v = table.concat(heads, "\n")
	for _, want in ipairs({ "For your class", "Dungeons that pay the most", "Upper Blackrock Spire", "Pix Xizzix's quests" }) do
		check(v:find(want, 1, true), "vendor page without " .. want .. ":\n" .. v)
	end
	local m = EverlookDBMainWindow
	m:GetScript("OnKeyDown")(m, "ESCAPE")
	check(m:IsShown() and w.page:IsShown() and not w.vendor:IsShown(), "Esc goes back to the dungeon")
	C_CurrencyInfo = was
	check(#MOCK.errors == 0, table.concat(MOCK.errors, "\n"))
	EverlookDBMainWindow:Hide()
end)
