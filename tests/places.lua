-- Where things are and who does what: the zone map where the game only knows the continent, quest givers and takers
-- (NPCs, objects, items, talk windows), where objectives move forward, and trainers' lists. Shares run.lua's helpers.

-- Two continents with zone maps laid out as boxes: { parent, x1, x2, y1, y2 }. Ashenvale's and Darkshore's overlap.
local ZONES = { [1429] = { 1415, 0.40, 0.50, 0.60, 0.70 }, [1436] = { 1415, 0.35, 0.45, 0.65, 0.85 },
	[1439] = { 1414, 0.40, 0.50, 0.20, 0.36 }, [1440] = { 1414, 0.40, 0.60, 0.32, 0.50 } }
local W
-- best: the map the game answers with; on, x, y: the continent the player is on and the spot there
local function mapWorld(best, on, x, y)
	W = { best = best, on = on, x = x, y = y }
	stub("GetInstanceInfo", function() return "", W.instance and "party" or "none", 1, "", 5, 0, false, W.instance or 0 end)
	stub("C_Map", {
		GetBestMapForUnit = function() return W.best end,
		GetMapInfo = function(id)
			if id == 1414 or id == 1415 then return { mapID = id, mapType = 2, parentMapID = 947 } end
			if ZONES[id] then return { mapID = id, mapType = 3, parentMapID = ZONES[id][1] } end
		end,
		GetPlayerMapPosition = function(id)
			if W.instance or not W.x then return nil end
			local zx, zy = W.x, W.y
			if id ~= W.on then
				local z = ZONES[id]
				if not z or z[1] ~= W.on then return nil end
				zx, zy = (W.x - z[2]) / (z[3] - z[2]), (W.y - z[4]) / (z[5] - z[4])
			end
			return { GetXY = function() return zx, zy end }
		end,
		GetMapRectOnMap = function(id, top)
			local z = ZONES[id]
			if z and z[1] == top then return z[2], z[3], z[4], z[5] end
			return 0, 0, 0, 0
		end,
		-- the northern zone first, as the game has it at Blackfathom's cave
		GetMapInfoAtPosition = function(top, px, py)
			for _, id in ipairs({ 1429, 1436, 1439, 1440 }) do
				local z = ZONES[id]
				if z[1] == top and px > z[2] and px < z[3] and py > z[4] and py < z[5] then return { mapID = id, mapType = 3, parentMapID = top } end
			end
			return { mapID = top, mapType = 2, parentMapID = 947 }
		end,
	})
end
-- creatures next to the player in that world
local function plates(guids)
	local map = C_Map
	nearWorld(guids)
	stub("C_Map", map)
end
local function npcWindow(guid)
	for _, name in ipairs({ "UnitPlayerControlled", "UnitHealthMax", "UnitClassification", "UnitCreatureType", "UnitCreatureFamily", "UnitReaction" }) do
		stub(name, function() return nil end)
	end
	stub("UnitGUID", function(u) if u == "npc" then return guid end end)
	stub("UnitExists", function(u) return u == "npc" and guid ~= nil end)
	stub("UnitIsPlayer", function() return false end)
	stub("UnitName", function(u) return u == "player" and "Tester" or "Somebody" end)
	stub("UnitLevel", function() return 12 end)
end
local function noContinent(t, path)
	for k, v in pairs(t) do
		if k == 1414 or k == 1415 then return path .. "." .. k end
		if type(k) == "string" and (k:find("1414", 1, true) or k:find("1415", 1, true)) then return path .. "." .. k end
		if type(v) == "string" and v:find("^141[45]:") then return path .. "." .. tostring(k) end
		if type(v) == "table" then
			local bad = noContinent(v, path .. "." .. tostring(k))
			if bad then return bad end
		end
	end
	return nil
end

step("places: in a barn or cave without a zone map the zone's own map is noted, never the continent", function()
	resetTrust()
	-- Moonbrook's barn: the game answers Eastern Kingdoms; logged in there, so no zone was seen before
	mapWorld(1415, 1415, 0.394, 0.799)
	plates({ "Creature-0-1-2-3-4201-0000BA0001" })
	EverlookDBData.npc[4201] = nil
	tick(1)
	local n = EverlookDBData.npc[4201]
	check(n and n.z and n.z[1436] == 1 and n.p and n.p[1436] and n.p[1436]["440:745"] == 1, "not on Westfall's map")
	check(not noContinent(n, "npc"), "a continent was saved: " .. tostring(noContinent(n, "npc")))
	unstubAll()
end)

step("places: the zone the player walked in from goes before the outline the spot falls in", function()
	resetTrust()
	-- Blackfathom's cave: on Ashenvale's map and on Darkshore's, and the game has Darkshore at the spot
	mapWorld(1440, 1414, 0.44, 0.40)
	MOCK.Fire("ZONE_CHANGED_NEW_AREA"); runTimers(3)
	W.best, W.x, W.y = 1414, 0.44, 0.35
	plates({ "Creature-0-1-2-3-4202-0000BA0002" })
	EverlookDBData.npc[4202] = nil
	tick(1)
	local n = EverlookDBData.npc[4202]
	check(n and n.z[1440] == 1 and not n.z[1439] and next(n.p) == 1440, "the zone walked in from was not used")
	-- and it holds only while the player stands on that map
	W.x, W.y = 0.44, 0.25
	EverlookDBData.npc[4202] = nil
	tick(1)
	n = EverlookDBData.npc[4202]
	check(n and n.z[1439] == 1 and not n.z[1440], "a zone the player had left was used")
	unstubAll()
end)

step("places: near a border the game names the neighbour: without the zone walked in from the place stays unknown", function()
	resetTrust()
	-- last seen on the other continent, then in Blackfathom's cave: Darkshore at the spot, Ashenvale 300 yards south
	mapWorld(1429, 1415, 0.45, 0.65)
	MOCK.Fire("ZONE_CHANGED_NEW_AREA"); runTimers(3)
	W.best, W.on, W.x, W.y = 1414, 1414, 0.44, 0.35
	plates({ "Creature-0-1-2-3-4207-0000BA0007" })
	EverlookDBData.npc[4207] = nil
	tick(1)
	local n = EverlookDBData.npc[4207]
	check(n and n.name and n.z == nil and n.p == nil, "Darkshore was taken for Ashenvale")
	unstubAll()
end)

step("places: no zone at the spot, no position or inside a dungeon: the place stays unknown", function()
	resetTrust()
	local id = 4203
	local function look(what)
		plates({ "Creature-0-1-2-3-" .. id .. "-0000BA0003" })
		EverlookDBData.npc[id] = nil
		tick(1)
		local n = EverlookDBData.npc[id]
		check(n and n.name == "Kobold Vermin", what .. ": the NPC itself was lost")
		check(n.z == nil and not noContinent(n, "npc"), what .. ": a place was made up")
		id = id + 1
		return n
	end
	mapWorld(1414, 1414, 0.90, 0.90)
	check(look("open sea").p == nil, "open sea: a spot")
	W.x = nil
	look("no position")
	W.x, W.y, W.instance = 0.44, 0.35, 48
	check(look("dungeon").zi[48] == 1, "dungeon: its own ID was lost")
	-- a client without the map functions still never saves the continents it is known to have
	stub("C_Map", { GetBestMapForUnit = function() return 1414 end, GetPlayerMapPosition = C_Map.GetPlayerMapPosition })
	W.instance = nil
	look("no map functions")
	unstubAll()
end)

step("places: quests, fishing and reputation use the same zone map", function()
	mapWorld(1415, 1415, 0.394, 0.799)
	npcWindow("Creature-0-1-2-3-4210-0000BA0010")
	stub("GetQuestID", function() return 95940 end)
	stub("GetTitleText", function() return "My First Alchemy Set" end)
	MOCK.Fire("QUEST_DETAIL")
	local q = EverlookDBData.quest[95940]
	check(q.from == "u:4210" and q.fromAt == "1436:440:745", "giver's spot: " .. tostring(q.fromAt))
	stub("GetNumLootItems", function() return 1 end)
	stub("GetLootSlotLink", function() return "|Hitem:6291:|h[x]|h" end)
	stub("GetLootSourceInfo", function() return end)
	stub("IsFishingLoot", function() return true end)
	MOCK.Fire("LOOT_READY"); MOCK.Fire("LOOT_CLOSED")
	check(EverlookDBData.loot["f:1436"] and not EverlookDBData.loot["f:1415"], "fishing")
	local map, x, y = ns.Place()
	check(map == 1436 and math.abs(x - 0.44) < 0.001 and math.abs(y - 0.745) < 0.001, "ns.Place, which reputation reads")
	unstubAll()
end)

step("quests: a quest an item starts names the item; one a player shares names nobody; neither gets a spot", function()
	mapWorld(1436, 1415, 0.394, 0.799)
	npcWindow(nil)
	stub("UnitGUID", function(u) if u == "npc" or u == "player" then return "Player-1-0000BA11" end end)
	stub("GetTitleText", function() return "Find OOX-17/TN!" end)
	stub("GetQuestID", function() return 95941 end)
	MOCK.bag, MOCK.bagSlots = { [2] = { id = 8623 }, [3] = { id = 159 } }, 3
	C_Container.GetContainerItemQuestInfo = function(_, slot) return { isQuestItem = slot == 2, questID = slot == 2 and 95941 or nil, isActive = false } end
	EverlookDBData.quest[95941], EverlookDBData.quest[95942] = { from = "u:5", fromAt = "1436:1:1" }, nil
	MOCK.Fire("QUEST_DETAIL", 0)
	local q = EverlookDBData.quest[95941]
	check(q.from == "i:8623" and q.fromAt == nil, "start item: " .. tostring(q.from) .. " at " .. tostring(q.fromAt))
	stub("GetQuestID", function() return 95942 end)
	MOCK.Fire("QUEST_DETAIL")
	q = EverlookDBData.quest[95942]
	check(q.title and q.offeredAt == 12 and q.from == nil and q.fromAt == nil, "a shared quest's giver: " .. tostring(q.fromAt))
	-- a start item number the game hides is asked of the bags too, and throws nothing
	stub("GetQuestID", function() return 95941 end)
	EverlookDBData.quest[95941] = nil
	MOCK.Fire("QUEST_DETAIL", MOCK.Secret(8623))
	check(EverlookDBData.quest[95941].from == "i:8623", "hidden start item")
	C_Container.GetContainerItemQuestInfo, MOCK.bag, MOCK.bagSlots = nil, {}, nil
	unstubAll()
end)

step("quests: a talk window's list names givers and takers, also of quests never taken; a quest's own window wins", function()
	mapWorld(1436, 1415, 0.394, 0.799)
	npcWindow("GameObject-0-1-2-3-4220-0000BA0020")
	stub("C_GossipInfo", {
		GetAvailableQuests = function() return { { questID = 95950, title = "WANTED: Somebody", questLevel = 14 },
			{ questID = MOCK.Secret(95951), title = "Hidden" }, { questID = 95954, title = "" }, { questID = 95952, title = MOCK.Secret("x"), questLevel = MOCK.Secret(3) }, "junk" } end,
		GetActiveQuests = function() return { { questID = 95953, title = "Bring Pelts", questLevel = 10, isComplete = false } } end,
	})
	for i = 95950, 95954 do EverlookDBData.quest[i] = nil end
	MOCK.Fire("GOSSIP_SHOW")
	local q = EverlookDBData.quest
	check(q[95950].from == "o:4220" and q[95950].fromAt == "1436:440:745" and q[95950].offeredAt == 12 and q[95950].level == 14
		and q[95950].title == "WANTED: Somebody", "an offered quest")
	check(q[95951] == nil and q[95952].from == "o:4220" and q[95952].title == nil and q[95952].level == nil, "hidden values")
	check(q[95954].from == "o:4220" and q[95954].title == nil, "an empty title was saved")
	check(q[95953].to == "o:4220" and q[95953].toAt == "1436:440:745" and q[95953].from == nil and q[95953].offeredAt == nil, "an active quest")
	-- the same window again changes nothing; at a lower level only that
	local before = ns.Status().unsaved
	MOCK.time = MOCK.time + 1
	MOCK.Fire("GOSSIP_SHOW")
	MOCK.time = MOCK.time + 1
	check(ns.Status().unsaved == before, "counted as new again")
	stub("UnitLevel", function() return 9 end)
	q[95950].from, q[95950].fromAt = "u:7", "1429:1:1"
	MOCK.Fire("GOSSIP_SHOW")
	check(q[95950].offeredAt == 9 and q[95950].from == "u:7" and q[95950].fromAt == "1429:1:1", "a known giver was replaced")
	unstubAll()
	-- the hand-in window names the taker before the quest is complete
	mapWorld(1436, 1415, 0.394, 0.799)
	npcWindow("Creature-0-1-2-3-4221-0000BA0021")
	stub("GetQuestID", function() return 95953 end)
	MOCK.Fire("QUEST_PROGRESS")
	check(q[95953].to == "u:4221", "the hand-in window: " .. tostring(q[95953].to))
	MOCK.Fire("GOSSIP_CLOSED")
	unstubAll()
end)

step("quests: where an objective moves forward is noted on a coarse grid; bought and mailed items are not", function()
	mapWorld(1436, 1415, 0.394, 0.799)
	local have = { 0, 0 }
	stub("C_QuestLog", {
		GetQuestObjectives = function()
			return { { text = "Boars slain", type = "monster", numFulfilled = have[1], numRequired = 8 },
				{ text = "Tusk", type = "item", numFulfilled = have[2], numRequired = 4 } }
		end,
	})
	EverlookDBData.quest[95960] = nil
	MOCK.Fire("QUEST_ACCEPTED", 95960)
	-- the log has the new count a moment after the event
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); have[1] = 1
	runTimers(2)
	local q = EverlookDBData.quest[95960]
	check(q.spots and q.spots[1] and q.spots[1][1436]["440:740"] == 1 and q.spots[1][1436].n == 1 and q.spots[2] == nil, "a kill's spot")
	-- or before it
	have[1] = 2
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	check(q.spots[1][1436]["440:740"] == 2, "a second kill")
	have[2] = 1
	MOCK.time = MOCK.time + 60
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	check(q.spots[2] == nil, "an item that was not looted got a spot")
	stub("GetNumLootItems", function() return 0 end)
	MOCK.Fire("LOOT_READY"); MOCK.Fire("LOOT_CLOSED")
	have[2] = 2
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	check(q.spots[2] and q.spots[2][1436]["440:740"] == 1, "a looted item")
	-- giving some back, and a count the game hides, note nothing and throw nothing
	have[1] = 1
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	have[1] = MOCK.Secret(5)
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	MOCK.Fire("QUEST_WATCH_UPDATE", MOCK.Secret(95960)); runTimers(2)
	check(q.spots[1][1436]["440:740"] == 2, "counted again")
	-- no more than a dozen spots a map, and a dungeon by its map ID only
	have[1] = 2
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	for i = 1, 30 do
		W.x, have[1] = 0.355 + i * 0.002, 2 + i
		MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	end
	local cells = 0
	for k in pairs(q.spots[1][1436]) do if k ~= "n" then cells = cells + 1 end end
	check(cells == 12 and q.spots[1][1436].n == 12, "spots kept: " .. cells)
	W.instance, have[1] = 36, 50
	MOCK.Fire("QUEST_WATCH_UPDATE", 95960); runTimers(2)
	check(q.spots[1][36] and q.spots[1][36].n == 1 and next(q.spots[1][36]) == "n", "in a dungeon")
	unstubAll()
end)

step("quests: a standing to reach and the quest's own text have no place", function()
	mapWorld(1436, 1415, 0.394, 0.799)
	local have = 0
	stub("C_QuestLog", { GetQuestObjectives = function()
		return { { text = "Neutral / Friendly Magram Clan Centaur", type = "reputation", numFulfilled = have, numRequired = 1 },
			{ text = "Take the letter to Clerk Daltry.", type = "log", numFulfilled = have, numRequired = 1 },
			{ text = "Scout through the Jasperlode Mine", type = "event", numFulfilled = have, numRequired = 1 } }
	end })
	EverlookDBData.quest[95961] = nil
	MOCK.Fire("QUEST_ACCEPTED", 95961)
	have = 1
	MOCK.Fire("QUEST_WATCH_UPDATE", 95961); runTimers(2)
	local s = EverlookDBData.quest[95961].spots
	check(s and s[3] and s[3][1436]["440:740"] == 1 and s[1] == nil and s[2] == nil, "a place for something without one")
	unstubAll()
end)

step("trainers: a list that loads late is read, one that grows is read again, an empty one leaves no row", function()
	npcWindow("Creature-0-1-2-3-4230-0000BA0030")
	local rows = 0
	stub("GetNumTrainerServices", function() return rows end)
	stub("GetTrainerServiceInfo", function(i) return "Skill " .. i, "", "available" end)
	stub("GetTrainerServiceCost", function(i) return i * 10 end)
	stub("GetTrainerServiceLevelReq", function(i) return i end)
	EverlookDBData.trainer[4230], EverlookDBData.trainer[4231] = nil, nil
	MOCK.Fire("TRAINER_SHOW")
	tick(1)
	check(EverlookDBData.trainer[4230] == nil, "an empty list was saved")
	rows = 2
	tick(4)
	local t = EverlookDBData.trainer[4230]
	check(t and t.s["Skill 1"].c == 10 and t.s["Skill 2"].l == 2, "a list that loaded late was not read")
	-- the player shows what they already know in the window
	rows = 5
	MOCK.Fire("TRAINER_UPDATE"); tick(2)
	check(t.s["Skill 5"], "the longer list was not read")
	MOCK.Fire("TRAINER_CLOSED")
	rows = 6
	MOCK.Fire("TRAINER_UPDATE"); tick(5)
	check(not t.s["Skill 6"], "read after the window closed")
	-- a trainer whose list stays empty: known as a trainer, no row, and it stops asking
	npcWindow("Creature-0-1-2-3-4231-0000BA0031")
	rows = 0
	MOCK.Fire("TRAINER_SHOW"); runTimers(10)
	check(EverlookDBData.trainer[4231] == nil and EverlookDBData.npc[4231].svc.train == 1 and #MOCK.timers == 0, "an empty trainer")
	MOCK.Fire("TRAINER_CLOSED")
	unstubAll()
end)
