-- Reputation (Reputation.lua): each change with its faction id, amount, standing and cause; writ hand-ins with the NPC
-- and spot; writs per day and refusals; what a writ pouch gave. Shares run.lua's helpers.

local FACTIONS = {
	{ factionID = 2586, name = "Azeroth Commerce Authority", reaction = 5, currentStanding = 3200, hasBonusRepGain = false },
	{ factionID = 609, name = "Cenarion Circle", reaction = 4, currentStanding = 100, hasBonusRepGain = true },
	{ factionID = 576, name = "Timbermaw Hold", reaction = 6, currentStanding = 11000, hasBonusRepGain = false },
}
local function repWorld()
	stub("FACTION_STANDING_INCREASED", "Reputation with %s increased by %d.")
	stub("FACTION_STANDING_DECREASED", "Reputation with %s decreased by %d.")
	stub("FACTION_STANDING_INCREASED_ACH_BONUS", "Reputation with %s increased by %d. (+%.1f bonus)")
	stub("FACTION_STANDING_INCREASED_GENERIC", "Reputation with %s increased.")
	stub("ERR_QUEST_ALREADY_DONE_DAILY", "You have completed that daily quest today.")
	stub("NO_DAILY_QUESTS_REMAINING", "You cannot complete any more daily quests today.")
	stub("ERR_QUEST_FAILED_TOO_MANY_DAILY_QUESTS_I", "You have already completed %d daily quests today")
	stub("C_Reputation", {
		GetNumFactions = function() return #FACTIONS end,
		GetFactionDataByIndex = function(i) return FACTIONS[i] end,
		GetFactionDataByID = function(id) for _, f in ipairs(FACTIONS) do if f.factionID == id then return f end end end,
	})
	stub("UnitRace", function() return "Human", "Human", 1 end)
	stub("GetQuestResetTime", function() return 3600 end)
	stub("UnitAffectingCombat", function() return false end)
	stub("UnitLevel", function() return 30 end)
	stub("CheckInteractDistance", function() return false end)
end
local function line(text) MOCK.Fire("CHAT_MSG_COMBAT_FACTION_CHANGE", text) end
local function settle() MOCK.time = MOCK.time + 1; runTimers(2) end
local function keys(t) local out = {}; for k in pairs(t or {}) do out[#out + 1] = k end; table.sort(out); return table.concat(out, " ") end

step("rep: a quest hand-in's gain is counted with its faction id, standing, Diplomacy and the quest", function()
	repWorld()
	EverlookDBData.rep = nil
	MOCK.time = MOCK.time + 10
	MOCK.Fire("QUEST_TURNED_IN", 94300, 0, 0)
	FACTIONS[1].currentStanding = 3400
	line("Reputation with Azeroth Commerce Authority increased by 200.")
	settle()
	local g = EverlookDBData.rep.g
	check(g["2586:200:q94300:5:d:0"] == 1, "gain: " .. keys(g))
	check(EverlookDBData.rep.max["2586:q"] == 3400, "max value after")
	-- the line coming first, the hand-in a moment after, counts too
	MOCK.time = MOCK.time + 10
	line("Reputation with Azeroth Commerce Authority increased by 200.")
	MOCK.time = MOCK.time + 0.3
	MOCK.Fire("QUEST_TURNED_IN", 94300, 0, 0)
	settle()
	check(g["2586:200:q94300:5:d:0"] == 2, "late hand-in: " .. keys(g))
	unstubAll()
end)

step("rep: a kill is the creature id from its unit when it died; never the combat log", function()
	repWorld()
	local dead = false
	stub("UnitGUID", function(u) if u == "target" then return "Creature-0-5250-0-3-7158-00004A2B3C" end end)
	stub("UnitName", function(u) if u == "target" then return "Deadwood Shaman" end return "Tester" end)
	stub("UnitIsDead", function(u) return u == "target" and dead end)
	stub("UnitAffectingCombat", function() return true end)
	MOCK.time = MOCK.time + 10
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 133)   -- an attack: not the cause
	dead = true
	MOCK.Fire("UNIT_HEALTH", "target")
	line("Reputation with Timbermaw Hold increased by 20.")
	settle()
	local g = EverlookDBData.rep.g
	check(g["576:20:k7158:6:d:0"] == 1, "kill: " .. keys(g))
	check(EverlookDBData.rep.max["576:k"] == 11000, "kill ceiling")
	-- in a fight with no kill seen, a spell is not taken as the cause: unknown, with the zone
	dead = false
	MOCK.time = MOCK.time + 10
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 133)
	line("Reputation with Timbermaw Hold increased by 20.")
	settle()
	check(g["576:20:u1429:6:d:0"] == 1, "fight without a kill: " .. keys(g))
	for k in pairs(g) do check(not k:find("Creature", 1, true) and not k:find("5250", 1, true), "GUID part kept: " .. k) end
	unstubAll()
end)

step("rep: an item used out of combat, a bonus line, a faction only by name, a line without a number", function()
	repWorld()
	MOCK.bag[1] = { id = 269025, n = 1 }
	MOCK.bagSlots = 1
	MOCK.time = MOCK.time + 10
	C_Container.UseContainerItem(0, 1)
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 1284783)
	line("Reputation with Cenarion Circle increased by 150. (+15.0 bonus)")
	settle()
	local g = EverlookDBData.rep.g
	check(g["609:150:i269025:4:bd:150"] == 1, "item + bonus: " .. keys(g))
	-- a faction the list doesn't show: its name, without colons
	MOCK.time = MOCK.time + 10
	MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 1295629)
	MOCK.bag[1] = nil
	MOCK.time = MOCK.time + 0.1
	line("Reputation with Darkspear: Raiders decreased by 10.")
	settle()
	check(g["~Darkspear Raiders:-10:i269025:0:d:0"] == nil, "old item use counted")
	local found
	for k in pairs(g) do if k:find("^~Darkspear Raiders:%-10:") then found = k end end
	check(found == "~Darkspear Raiders:-10:s1295629:0:d:0", "by name: " .. tostring(found) .. " / " .. keys(g))
	-- "increased." with no number: the change in the faction's value
	MOCK.time = MOCK.time + 10
	FACTIONS[1].currentStanding = 3475
	line("Reputation with Azeroth Commerce Authority increased.")
	settle()
	check(g["2586:75:u1429:5:d:0"] == 1, "generic line: " .. keys(g))
	MOCK.bagSlots = 0
	unstubAll()
end)

step("rep: writ hand-ins note the NPC and spot, writs per day without a date, and refusals", function()
	repWorld()
	stub("UnitGUID", function(u) if u == "npc" then return "Creature-0-5250-0-3-256742-00004A2B3C" end end)
	stub("GetQuestID", function() return 94004 end)
	EverlookDBSettings.writDays = nil
	EverlookDBData.rep.daily = {}
	MOCK.time = MOCK.time + 10
	MOCK.Fire("QUEST_COMPLETE")
	MOCK.Fire("QUEST_TURNED_IN", 94004, 0, 0)
	local r = EverlookDBData.rep
	check(r.writ[94004] and r.writ[94004]["256742:1429:50:50"] == 1, "writ spot: " .. keys(r.writ[94004]))
	check(r.daily["n:1"] == 1, "one writ today: " .. keys(r.daily))
	MOCK.Fire("QUEST_TURNED_IN", 94212, 0, 0)
	check(r.daily["n:1"] == nil and r.daily["n:2"] == 1, "two writs today: " .. keys(r.daily))
	-- the same writ again today is refused
	MOCK.Fire("QUEST_DETAIL")
	MOCK.Fire("UI_ERROR_MESSAGE", 1, "You have completed that daily quest today.")
	check(r.daily["f:dd:2:1:w"] == 1, "refusal: " .. keys(r.daily))
	MOCK.Fire("CHAT_MSG_SYSTEM", "You have already completed 2 daily quests today")
	check(r.daily["f:td:2:1:w"] == 1, "too many: " .. keys(r.daily))
	MOCK.Fire("QUEST_TURNED_IN", 94004, 0, 0)
	check(r.daily["2:94004"] == 1 and r.daily["n:3"] == 1, "twice in a day: " .. keys(r.daily))
	-- nothing that names the day or the character in the data
	for k in pairs(r.daily) do check(not k:find("Tester", 1, true), "name in " .. k) end
	check(not hasText(EverlookDBData, "Tester"), "the character's name is in the data")
	for _, v in pairs(EverlookDBSettings.writDays) do check(v.n == 3, "settings day count") end
	unstubAll()
end)

step("rep: a writ coin pouch's contents (loot window, or chat lines and currency)", function()
	repWorld()
	MOCK.bagSlots = 1
	MOCK.bag[1] = { id = 284583, n = 1, loot = true }
	local money = 1000
	stub("GetMoney", function() return money end)
	stub("GetNumLootItems", function() return 2 end)
	stub("GetLootSlotLink", function(i) return i == 1 and "|Hitem:262902:|h[x]|h" or "|Hcurrency:3402:|h[Merchant's Favor]|h" end)
	stub("GetLootSlotInfo", function(i) return nil, nil, i == 1 and 2 or 15 end)
	stub("GetLootSourceInfo", function() return nil end)
	stub("IsFishingLoot", function() return false end)
	MOCK.time = MOCK.time + 10
	C_Container.UseContainerItem(0, 1)
	MOCK.Fire("LOOT_OPENED")
	money = 1500
	MOCK.Fire("LOOT_CLOSED")
	runTimers(2)
	local o = EverlookDBData.rep.open[284583]
	check(o and o.n == 1 and o.i[262902][1] == 1 and o.i[262902][2] == 2, "pouch items: " .. keys(o and o.i))
	check(o.c[3402][2] == 15 and o.m == 500 and o.mn == 1, "pouch currency and money")
	-- no loot window: the "You receive item" line
	stub("GetNumLootItems", function() return 0 end)
	MOCK.bag[1] = { id = 262889, n = 1 }
	MOCK.time = MOCK.time + 10
	C_Container.UseContainerItem(0, 1)
	MOCK.Fire("CHAT_MSG_LOOT", "You receive item: |Hitem:280000:|h[Writ]|h.")
	MOCK.time = MOCK.time + 4
	runTimers(2)
	local s = EverlookDBData.rep.open[262889]
	check(s and s.n == 1 and s.i[280000][1] == 1, "sealed writ: " .. keys(s and s.i))
	MOCK.bag[1], MOCK.bagSlots = nil, 0
	unstubAll()
end)

step("rep: paused records nothing, and the combat log is never registered", function()
	repWorld()
	local before = 0
	for _, v in pairs(EverlookDBData.rep.g) do before = before + v end
	ns.SetPaused(true)
	MOCK.time = MOCK.time + 10
	line("Reputation with Timbermaw Hold increased by 20.")
	settle()
	ns.SetPaused(false)
	local after = 0
	for _, v in pairs(EverlookDBData.rep.g) do after = after + v end
	check(after == before, "recorded while paused")
	for _, w in ipairs(MOCK.widgets) do
		check(not (w.__events and w.__events.COMBAT_LOG_EVENT_UNFILTERED), "combat log registered")
	end
	check(ns.RepStatus().changes == after, "status count")
	unstubAll()
end)
