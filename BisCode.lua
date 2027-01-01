-- EverlookDB: the BiS set code from everlookdb.com/bis.html, read back into ids. It is the groundwork for a later
-- "what to farm" list (/edb bis paste); nothing calls it yet and EverlookDB.toc does not list it, so the game never
-- loads it: no load time, no memory. The release that adds the list adds this file to the toc; it is a library only
-- (no frames, no events, nothing at load but two small tables).
-- The format is Quarry's docs/bis-code.md; the site's encoder is Quarry's web/biscode.js. The code holds ids only
-- (spec, phase, faction, per slot the item, random suffix and enchant); names, sources, drop chances, vendors and
-- coordinates come from this addon's own data (LootData.lua and friends). Tests: tests/biscode.lua.
local _, ns = ...
ns = ns or {}

local B = {}
ns.BisCode = B

B.VERSION = 1
-- Append only, the same numbers as web/biscode.js: a number never changes meaning.
B.SPECS = {
	"druid_balance", "druid_feral_bear", "druid_feral_cat", "druid_restoration",
	"hunter_bm", "hunter_mm", "hunter_sv",
	"mage_arcane", "mage_ffb", "mage_fire", "mage_frost",
	"paladin_holy", "paladin_protection", "paladin_retribution", "paladin_retribution_holyshock",
	"priest_discipline", "priest_holy", "priest_shadow",
	"rogue_assassination", "rogue_combat", "rogue_subtlety",
	"shaman_elemental", "shaman_enhancement", "shaman_restoration",
	"warlock_affliction_wrack", "warlock_demonology_fire", "warlock_demonology_shadow", "warlock_destruction",
	"warrior_arms", "warrior_fury", "warrior_protection",
}
B.PHASES = { "preraid", "raid" }
-- 0 is a set between the named ones (estimated); 1-5 the budget slider's named sets; 6 a safer set
B.SETS = { [0] = "between", "cheap", "value", "reasonable", "realistic", "best", "safer" }
B.EFFORTS = { "easy", "medium", "hard" }
B.SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
	"finger1", "finger2", "trinket1", "trinket2", "mainhand", "offhand", "ranged" }

B.MESSAGES = {
	empty = "No code: paste the code from everlookdb.com/bis.html.",
	chars = "This is not a BiS code: it has characters a code never has.",
	short = "This code is cut off: copy the whole line again.",
	checksum = "This code is damaged or cut off, or it is not a BiS code: copy the whole line again.",
	version = "This code is format %d, made by a newer everlookdb.com than this reader (format %d and older): update EverlookDB.",
	spec = "This code is for a spec this reader does not know (number %d): update EverlookDB.",
	phase = "This code is for a phase this reader does not know (number %d): update EverlookDB.",
	set = "This code names a set this reader does not know (number %d): update EverlookDB.",
	bad = "This code is damaged: copy the whole line again.",
}

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local VALUE = {}
for i = 1, 64 do VALUE[B64:byte(i)] = i - 1 end

local floor = math.floor

local function unb64(s)
	local out, acc, bits = {}, 0, 0
	for i = 1, #s do
		local v = VALUE[s:byte(i)]
		if not v then return nil end
		acc = acc * 64 + v
		bits = bits + 6
		if bits >= 8 then
			bits = bits - 8
			local p = 2 ^ bits
			out[#out + 1] = floor(acc / p) % 256
			acc = acc % p
		end
	end
	return out
end

-- Fletcher-16 (mod 255) over bytes 1..n: the sum of sums, the sum
local function fletcher(b, n)
	local x, y = 0, 0
	for i = 1, n do
		x = (x + b[i]) % 255
		y = (y + x) % 255
	end
	return y, x
end
B.fletcher = fletcher

local function fail(kind, ...)
	return nil, kind, string.format(B.MESSAGES[kind], ...)
end

local function bit(b, at, i) -- i counted from 0; bitmap starts at byte `at` (1-based)
	local byte = b[at + floor(i / 8)] or 0
	return floor(byte / 2 ^ (7 - i % 8)) % 2 == 1
end

local function date(days)
	if days <= 0 then return nil end
	-- civil date from days since 2000-01-01 (Howard Hinnant's algorithm), no os.date: the game has none to trust here
	local z = days + 10957 + 719468
	local era = floor(z / 146097)
	local doe = z - era * 146097
	local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
	local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
	local mp = floor((5 * doy + 2) / 153)
	local d = doy - floor((153 * mp + 2) / 5) + 1
	local m = mp < 10 and mp + 3 or mp - 9
	local y = yoe + era * 400 + (m <= 2 and 1 or 0)
	return string.format("%04d-%02d-%02d", y, m, d)
end

-- The code -> { version, spec, phase, side ("A"|"H"), effort (nil when not given), set = { kind, n }, built
-- ("YYYY-MM-DD" or nil), slots = { { slot, item, randomSuffix (nil), enchant (nil), swapped }, ... } in SLOTS order },
-- or nil, error kind, message (B.MESSAGES). The checksum is checked before the version, so a damaged code never reads
-- as one from the future.
function B.Decode(code)
	local text = type(code) == "string" and code:gsub("%s+", "") or ""
	if text == "" then return fail("empty") end
	local b = unb64(text)
	if not b then return fail("chars") end
	local n = #b
	if n < 16 then return fail("short") end
	local c1, c2 = fletcher(b, n - 2)
	if c1 ~= b[n - 1] or c2 ~= b[n] then return fail("checksum") end
	local body = n - 2
	if b[1] > B.VERSION then return fail("version", b[1], B.VERSION) end
	if b[1] < 1 then return fail("bad") end
	local flags = b[2]
	if flags > 7 then return fail("bad") end
	if not B.PHASES[b[3]] then
		if b[3] == 0 then return fail("bad") end
		return fail("phase", b[3])
	end
	if not B.SPECS[b[4]] then
		if b[4] == 0 then return fail("bad") end
		return fail("spec", b[4])
	end
	if not B.SETS[b[5]] then return fail("set", b[5]) end
	local out = {
		version = b[1], spec = B.SPECS[b[4]], phase = B.PHASES[b[3]], side = flags % 2 == 1 and "H" or "A",
		effort = B.EFFORTS[floor(flags / 2) % 4], set = { kind = B.SETS[b[5]], n = b[6] },
		built = date(b[7] * 256 + b[8]), slots = {},
	}
	for i = #B.SLOTS, 23 do
		if bit(b, 9, i) or bit(b, 12, i) then return fail("bad") end
	end
	local pos = 15
	local function read()
		local v = 0
		for k = 1, 4 do
			if pos > body then return nil end
			local x = b[pos]
			pos = pos + 1
			if k == 1 and x == 128 then return nil end
			v = v * 128 + x % 128
			if x < 128 then return v end
		end
		return nil
	end
	for i = 0, #B.SLOTS - 1 do
		local has, sw = bit(b, 9, i), bit(b, 12, i)
		if has then
			local v = read()
			if not v or v < 4 then return fail("bad") end
			local hasSfx, hasEnch = floor(v / 2) % 2 == 1, v % 2 == 1
			local sfx = hasSfx and read() or 0
			local ench = hasEnch and read() or 0
			if not sfx or not ench or (hasSfx and sfx == 0) or (hasEnch and ench == 0) then return fail("bad") end
			out.slots[#out.slots + 1] = { slot = B.SLOTS[i + 1], item = floor(v / 4), randomSuffix = sfx > 0 and sfx or nil,
				enchant = ench > 0 and ench or nil, swapped = sw }
		elseif sw then
			return fail("bad")
		end
	end
	if pos ~= body + 1 then return fail("bad") end
	return out
end

return B
