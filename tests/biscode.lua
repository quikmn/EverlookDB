-- BisCode.lua, the reader of everlookdb.com's BiS set code (Quarry's docs/bis-code.md): it reads the codes Quarry's
-- encoder wrote (the same EXAMPLES as Quarry's tools/test_biscode.mjs), refuses damaged codes and codes from a newer
-- format with a clear message, and the game never loads it (not in the toc) until the farm list ships.
local ROOT = ...
local failures, passes = {}, 0
local function step(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passes = passes + 1
		print("  ok   " .. name)
	else
		failures[#failures + 1] = name
		print("  FAIL " .. name .. "\n         " .. tostring(err))
	end
end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end

local ns = {}
local chunk = assert(loadfile(ROOT .. "/BisCode.lua"))
chunk("EverlookDB", ns)
local B = ns.BisCode

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function bytesOf(code)
	local out, acc, bits = {}, 0, 0
	for i = 1, #code do
		acc = acc * 64 + (B64:find(code:sub(i, i), 1, true) - 1)
		bits = bits + 6
		if bits >= 8 then bits = bits - 8; local p = 2 ^ bits; out[#out + 1] = math.floor(acc / p) % 256; acc = acc % p end
	end
	return out
end
local function codeOf(b)
	local out, acc, bits = {}, 0, 0
	for i = 1, #b do
		acc = acc * 256 + b[i]
		bits = bits + 8
		while bits >= 6 do bits = bits - 6; local p = 2 ^ bits; local v = math.floor(acc / p); out[#out + 1] = B64:sub(v + 1, v + 1); acc = acc % p end
	end
	if bits > 0 then local v = acc * 2 ^ (6 - bits); out[#out + 1] = B64:sub(v + 1, v + 1) end
	return table.concat(out)
end
-- the body changed and the checksum made right again
local function resealed(code, edit)
	local b = bytesOf(code)
	b[#b] = nil; b[#b] = nil
	edit(b)
	local y, x = B.fletcher(b, #b)
	b[#b + 1] = y; b[#b + 1] = x
	return codeOf(b)
end

local HOLY = "AQYBEQUAJob__4AAAACEiVStDMLwGITCOIOFOMPMUMLwFMLAKISJWIOfCIW5eIS-bILxYLVEg6FAhNtAxJY4Fak"
local HOLY_ITEMS = { 16693, 1443, 273926, 18510, 12462, 276884, 273925, 272394, 16694, 13282, 22334, 18395, 11832, 1713, 13360, 19312, 279246 }
local FURY = "AQUCHgYDJoaYAoAQAgCDiwGUF4OiKuV0gu45jmPGinjBUMbn"

step("the Holy Priest pre-raid dream set decodes to its 17 items", function()
	local s = assert(B.Decode(HOLY))
	eq(s.version, 1, "version"); eq(s.spec, "priest_holy", "spec"); eq(s.phase, "preraid", "phase"); eq(s.side, "A", "side")
	eq(s.effort, "hard", "effort"); eq(s.set.kind, "best", "set"); eq(s.set.n, 0, "stop"); eq(s.built, "2027-01-01", "built")
	eq(#s.slots, 17, "slots")
	for i, r in ipairs(s.slots) do
		eq(r.slot, B.SLOTS[i], "slot " .. i); eq(r.item, HOLY_ITEMS[i], r.slot)
		eq(r.randomSuffix, nil, r.slot .. " suffix"); eq(r.enchant, nil, r.slot .. " enchant"); eq(r.swapped, false, r.slot .. " swapped")
	end
end)

step("Horde Fury raid: safer set 3, a suffix, enchants, swaps, no off hand", function()
	local s = assert(B.Decode(FURY))
	eq(s.spec, "warrior_fury", "spec"); eq(s.phase, "raid", "phase"); eq(s.side, "H", "side"); eq(s.effort, "medium", "effort")
	eq(s.set.kind, "safer", "set"); eq(s.set.n, 3, "stop")
	local want = {
		{ "head", 12640, nil, 2583, false }, { "back", 13386, 13044, nil, true }, { "chest", 11726, nil, 1891, false },
		{ "mainhand", 287070, nil, nil, true }, { "ranged", 2100, nil, nil, false },
	}
	eq(#s.slots, #want, "slots")
	for i, w in ipairs(want) do
		local r = s.slots[i]
		eq(r.slot, w[1], "slot " .. i); eq(r.item, w[2], w[1]); eq(r.randomSuffix, w[3], w[1] .. " suffix")
		eq(r.enchant, w[4], w[1] .. " enchant"); eq(r.swapped, w[5], w[1] .. " swapped")
	end
end)

step("spaces and line breaks from a copy are fine", function()
	local s = assert(B.Decode(" " .. HOLY:sub(1, 30) .. "\n" .. HOLY:sub(31) .. " "))
	eq(s.spec, "priest_holy")
end)

step("the spec numbers are web/biscode.js's", function()
	eq(#B.SPECS, 31, "specs"); eq(B.SPECS[17], "priest_holy"); eq(B.SPECS[31], "warrior_protection"); eq(B.SPECS[30], "warrior_fury")
	eq(B.SETS[0], "between"); eq(B.SETS[4], "realistic"); eq(B.SETS[6], "safer")
end)

step("bad input gets a clear message, never a set", function()
	local function kind(code) local s, k, msg = B.Decode(code); assert(s == nil and msg, "no message for " .. tostring(code)); return k end
	eq(kind(nil), "empty"); eq(kind(""), "empty"); eq(kind("   "), "empty")
	eq(kind("AQYB EQ!"), "chars"); eq(kind("AQYBEQUA"), "short")
	eq(kind(HOLY:sub(1, -6)), "checksum", "cut off")
	eq(kind(HOLY:sub(1, 40) .. (HOLY:sub(41, 41) == "A" and "B" or "A") .. HOLY:sub(42)), "checksum", "one character changed")
	eq(kind("ATYAySwAAGQ8lsAAAAAABAAAAAAAAABAAAAAAAACAMUBLAEBTQD6AQE5EAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"), "checksum", "a trade plan code")
	eq(kind(resealed(HOLY, function(b) b[2] = b[2] + 8 end)), "bad", "reserved flag")
	eq(kind(resealed(HOLY, function(b) b[11] = b[11] + 1 end)), "bad", "reserved slot bit")
	eq(kind(resealed(HOLY, function(b) b[11] = 0; b[14] = 128 end)), "bad", "swapped slot with no item")
	eq(kind(resealed(HOLY, function(b) b[#b + 1] = 0 end)), "bad", "bytes left over")
	eq(kind(resealed(HOLY, function(b) for i = #b, 16, -1 do b[i] = nil end; b[15] = 128 end)), "bad", "empty first group")
	eq(kind(resealed(HOLY, function(b) table.insert(b, 15, 255); table.insert(b, 15, 255); table.insert(b, 15, 255) end)), "bad", "varint too long")
	eq(kind(resealed(HOLY, function(b) b[15], b[16], b[17] = 0, 0, 0 end)), "bad", "item 0")
	eq(kind(resealed(HOLY, function(b) b[1] = 0 end)), "bad", "version 0")
	local s, k, msg = B.Decode(resealed(HOLY, function(b) b[4] = 200 end))
	eq(k, "spec"); eq(msg, "This code is for a spec this reader does not know (number 200): update EverlookDB.")
	eq(kind(resealed(HOLY, function(b) b[3] = 9 end)), "phase")
	eq(kind(resealed(HOLY, function(b) b[5] = 7 end)), "set")
end)

step("a code from a newer format is refused with a message that says to update", function()
	local s, k, msg = B.Decode(resealed(HOLY, function(b) b[1] = 2; b[#b + 1] = 1; b[#b + 1] = 2 end))
	eq(s, nil); eq(k, "version")
	eq(msg, "This code is format 2, made by a newer everlookdb.com than this reader (format 1 and older): update EverlookDB.")
end)

step("the built date reads right across years", function()
	-- day 1 is 2000-01-02; 9862 is 2027-01-01; 11016 is 2030-02-28; 0 is no date
	local function at(days) return assert(B.Decode(resealed(HOLY, function(b) b[7] = math.floor(days / 256); b[8] = days % 256 end))).built end
	eq(at(1), "2000-01-02"); eq(at(9862), "2027-01-01"); eq(at(11016), "2030-02-28"); eq(at(0), nil)
	eq(at(59), "2000-02-29"); eq(at(65535), "2179-06-06")
end)

step("the game never loads it yet: not in EverlookDB.toc, and it makes no frames or events", function()
	local toc = assert(io.open(ROOT .. "/EverlookDB.toc")):read("*a")
	assert(not toc:find("BisCode.lua", 1, true), "BisCode.lua is in the toc before the farm list ships")
	local src = assert(io.open(ROOT .. "/BisCode.lua")):read("*a")
	for _, word in ipairs({ "CreateFrame", "RegisterEvent", "C_Timer", "SlashCmdList", "hooksecurefunc", "SavedVariables" }) do
		assert(not src:find(word, 1, true), "BisCode.lua uses " .. word)
	end
end)

print(string.format("  biscode: %d passed, %d failed", passes, #failures))
return #failures
