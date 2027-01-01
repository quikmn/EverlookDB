-- Boss kills and the Reals they give (EverlookDB.lua, ENCOUNTER_END): the gain goes to the encounter, a kill that gave
-- nothing is 0, a kill at the cap and a quest hand-in's gain are not counted as what the boss gives, and the second
-- kill of a boss the same day is told apart from the first. Shares run.lua's helpers.

local REAL = "|cffffffff|Hcurrency:3469:0|h[Tarnished Undermine Real]|h|r"
local have, cap = 20, 165
local serverNow, untilReset = 1800000000, 30000
local function bossWorld()
	stub("GetInstanceInfo", function() return "Blackrock Spire", "party", 1, "Normal", 5, 0, false, 229 end)
	stub("C_CurrencyInfo", { GetCurrencyInfo = function(id)
		if id == 3469 then return { currencyID = 3469, quantity = have, maxQuantity = cap } end
	end })
	stub("C_DateAndTime", { GetSecondsUntilDailyReset = function() return untilReset end })
	stub("GetServerTime", function() return serverNow end)
end
local function kill(enc, name)
	MOCK.time = MOCK.time + 30
	MOCK.Fire("ENCOUNTER_END", enc, name or "Boss", 1, 5, 1)
end
local function got(n)
	have = math.min(cap, have + n)
	MOCK.Fire("CURRENCY_DISPLAY_UPDATE", 3469, have, n)
	MOCK.Fire("CHAT_MSG_CURRENCY", "You receive currency: " .. REAL .. (n > 1 and (" x" .. n) or "") .. ".")
end
local function settle() MOCK.time = MOCK.time + 5; runTimers(2) end

step("boss: the Reals a kill gives go to its encounter, with the instance and the boss; a wipe is nothing", function()
	bossWorld()
	EverlookDBData.boss, EverlookDBChar = nil, { since = serverNow - 3 * 86400 }  -- the day memory ran before today
	-- the boss's name and id, seen on its unit before it died (Reputation.lua), never the combat log
	stub("UnitGUID", function(u) if u == "target" then return "Creature-0-5250-0-3-9816-00004A2B3C" end end)
	stub("UnitName", function(u) if u == "target" then return "Pyroguard Emberseer" end return "Tester" end)
	stub("UnitIsDead", function() return false end)
	MOCK.Fire("PLAYER_TARGET_CHANGED")
	MOCK.time = MOCK.time + 30
	MOCK.Fire("ENCOUNTER_END", 267, "Pyroguard Emberseer", 1, 5, 0)  -- a wipe
	check(EverlookDBData.boss == nil or EverlookDBData.boss[267] == nil, "a wipe was counted")
	kill(267, "Pyroguard Emberseer")
	MOCK.time = MOCK.time + 4
	got(1)
	settle()
	local b = EverlookDBData.boss[267]
	check(b and b.k == 1, "kill not watched")
	check(b.m[229] == 1 and b.u and b.u[9816] == 1, "instance or boss: " .. tostring(b.u and next(b.u)))
	check(b.f and b.f[3469] and b.f[3469][1] == 1, "first kill's Real: " .. tostring(b.f and b.f[3469] and next(b.f[3469])))
	check(b.a == nil and b.o == nil and b.x == nil and b.q == nil, "counted twice or elsewhere")
	-- the chat line alone (no amount from the update event) counts too, and a gain just before the event
	MOCK.time = MOCK.time + 30
	have = have + 3
	MOCK.Fire("CHAT_MSG_CURRENCY", "You receive currency: " .. REAL .. " x3.")
	MOCK.time = MOCK.time + 1
	MOCK.Fire("ENCOUNTER_END", 272, "General Drakkisath", 1, 5, 1)
	settle()
	local d = EverlookDBData.boss[272]
	check(d and d.f and d.f[3469][3] == 1, "the last boss's 3: " .. tostring(d and d.f and next(d.f[3469])))
	unstubAll()
end)

step("boss: a kill that gave nothing is 0; the second kill the same day is told apart", function()
	bossWorld()
	kill(268)                      -- first kill today, nothing comes in the window
	settle()
	local b = EverlookDBData.boss[268]
	check(b and b.f and b.f[3469][0] == 1, "0 Reals not noted")
	kill(267)                      -- again the same day
	settle()
	local a = EverlookDBData.boss[267]
	check(a.k == 2 and a.a and a.a[3469][0] == 1 and a.f[3469][1] == 1, "second kill: " .. tostring(a.a and next(a.a[3469])))
	-- after the daily reset it is a first kill again
	serverNow, untilReset = serverNow + untilReset + 10, 86390
	kill(267)
	MOCK.time = MOCK.time + 2
	got(1)
	settle()
	check(a.f[3469][1] == 2, "first kill after the reset: " .. tostring(a.f[3469][1]))
	check(EverlookDBChar.k[267] == 1 and EverlookDBChar.k[268] == nil, "day memory not started again")
	for k, v in pairs(EverlookDBChar) do
		check(type(v) ~= "string", "the day memory holds text: " .. k)
	end
	unstubAll()
end)

step("boss: at the cap a kill says nothing about what it gives", function()
	bossWorld()
	have = 163
	kill(269)
	MOCK.time = MOCK.time + 1
	got(3)                         -- only 2 fit
	settle()
	local b = EverlookDBData.boss[269]
	check(b and b.x and b.x[3469] == 1 and b.f == nil, "a cut-off gain counted as what the boss gives")
	kill(270)                      -- already full: no gain at all
	settle()
	local c = EverlookDBData.boss[270]
	check(c.x[3469] == 1 and c.f == nil, "a kill at the cap counted as 0")
	have = 20
	unstubAll()
end)

step("boss: Reals from a quest hand-in right after a kill are the quest's, not the boss's", function()
	bossWorld()
	kill(271)
	MOCK.time = MOCK.time + 1
	MOCK.Fire("QUEST_TURNED_IN", 96087, 0, 0)
	got(3)
	settle()
	local b = EverlookDBData.boss[271]
	check(b and b.q == 1 and b.f == nil, "the hand-in's Reals went to the boss")
	local q = EverlookDBData.quest[96087]
	check(q.got and q.got.c and q.got.c[3469][3] == 1, "the hand-in lost its Reals")
	-- outside an instance nothing is watched
	stub("GetInstanceInfo", function() return "Elwynn", "none" end)
	kill(273)
	settle()
	check(EverlookDBData.boss[273] == nil, "a kill outside an instance")
	unstubAll()
end)

step("boss: not known whether it is the first kill today until the day memory has run since a reset", function()
	bossWorld()
	EverlookDBChar = nil           -- new character, or before the game restarts after the update
	kill(274)
	MOCK.time = MOCK.time + 1
	got(1)
	settle()
	local b = EverlookDBData.boss[274]
	check(b.o and b.o[3469][1] == 1 and b.f == nil, "an unknown first kill counted as a first one")
	kill(274)
	settle()
	check(b.a and b.a[3469][0] == 1, "the second kill this session is known")
	-- a loading screen before anything came in: the kill says nothing and is left out
	kill(275)
	MOCK.Fire("PLAYER_ENTERING_WORLD")
	settle()
	check(EverlookDBData.boss[275] == nil, "a kill cut short by a loading screen counted as 0")
	unstubAll()
end)
