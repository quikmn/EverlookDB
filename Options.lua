-- EverlookDB: the settings window (the gear in the main window), chat commands and the Settings > AddOns entry, on
-- EverlookUI. Bare /edb opens the main window (Main.lua); this window is for sharing game data and the settings.
local ADDON, ns = ...
local UI = LibStub("EverlookUI-1")

local FILE = "World of Warcraft\\_forever_\\WTF\\Account\\<your account>\\SavedVariables\\EverlookDB.lua"
local UPLOAD_URL = "https://everlookdb.com/contribute.html"

local app = UI:NewApp({
  name = "EverlookDB",
  addon = ADDON,
  slash = "/edb",
  aliases = { "/everlookdb" },
  frameName = "EverlookDB",
  tagline = "WoW Forever's dungeons, loot and quests in game. While you play it shares game facts with EverlookDB.com, never anything about you.",
  windowDesc = "open EverlookDB: dungeons, their loot and quests",
  accent = { 1.0, 0.824, 0.0 }, -- EverlookDB gold
  position = function() return EverlookDBSettings end,
  feedbackURL = "https://github.com/quikmn/EverlookDB/issues",
})
ns.app = app

local function S() return EverlookDBSettings end

-- Bare /edb: the main window (dungeons, loot, quests), not this settings window.
function app:Toggle()
  if ns.Main then ns.Main.Toggle() else self:Open() end
end

local function sharing() return not ns.IsPaused() end
local function SetSharing(on)
  ns.SetPaused(not on)
  app:Refresh()
  if ns.Main and ns.Main.RefreshFooter then ns.Main.RefreshFooter() end
  app:Print(on and "sharing game data: on." or "sharing game data: off. Turn it on again in the settings.")
end

app:Setting({
  key = "sharing", type = "bool", label = "Share game data with EverlookDB",
  desc = "Notes loot, vendors, quests and where NPCs stand while you play, to fill in EverlookDB.com. Nothing about you.",
  keywords = { "collect", "collector", "data", "upload", "contribute", "on", "off" },
  get = function() return sharing() end, set = function(v) SetSharing(v) end,
})

app:Setting({
  key = "savedmessage", type = "bool", label = "Say \"data saved\" in chat after a save", keywords = { "message", "notification", "quiet", "announce" },
  get = function() return S().savedMessage end, set = function(v) S().savedMessage = v end,
})

app:Setting({
  key = "problemmessage", type = "bool", label = "Say in chat when something goes wrong",
  desc = "One line a session at most. The Sharing page always says what happened.",
  keywords = { "error", "problem", "warning", "message", "quiet" },
  get = function() return S().problemMessage end, set = function(v) S().problemMessage = v end,
})

app:Setting({
  key = "sparkles", type = "bool", label = "Show quest item sparkles",
  desc = "Keeps the glitter on quest objects you can loot, even after a graphics preset turns it off.",
  keywords = { "sparkle", "glitter", "shine", "quest item", "loot effect", "outline", "highlight", "graphics" },
  get = function() return S().questSparkles end, set = function(v) ns.SetSparkles(v) end,
})

local function StatusLine()
  local s = ns.Status()
  local line = ("Added so far: %d NPCs, %d loot sources (%d looted), %d objects, %d vendors, %d trainers, %d quests, %d items' sources."):format(
    s.npcs, s.loot, s.looted, s.objects, s.vendors, s.trainers, s.quests, s.got or 0)
  local beasts, tames, lore = ns.BeastStatus()
  if beasts > 0 then line = line .. (" Beast abilities: %d beasts (%d tames, %d Beast Lore reads)."):format(beasts, tames, lore) end
  return line
end

-- /edb on, off, toggle: sharing game data (the old /edb pause and /edb resume still work)
app:OnOff({ label = "Sharing game data", get = sharing, set = function(on) ns.SetPaused(not on) end })
app:StatusLines(function()
  local lines = { StatusLine() }
  for _, l in ipairs(ns.ReportLines()) do lines[#lines + 1] = l end
  lines[#lines + 1] = "Upload " .. FILE .. " on EverlookDB.com, or let the EverlookDB App do it."
  return lines
end)
app:Command("errors", "errors", "what went wrong, if anything", function()
  for _, l in ipairs(ns.ErrorLines()) do app:Print(l) end
end)
-- the main window's dungeons (DungeonPage.lua); a /reload after an update that added it doesn't load it yet
local function dungeons(fn)
  return function(rest)
    if ns.Loot and ns.Loot.Open then ns.Loot[fn](rest) return end
    app:Print("restart the game to finish the update: the dungeons, their loot and quests come with it.")
  end
end
app:Command("loot", "loot [words]", "a dungeon's loot; with words, it searches the loot of all of them", dungeons("Command"), { "drops" })
app:Command("quests", "quests [dungeon]", "a dungeon's quests, step by step", dungeons("QuestsCommand"), { "dungeons" })
app:Command("map", "map [dungeon]", "the map of the dungeon you're in, or of the one you name", function(rest)
  if ns.DungeonMap then ns.DungeonMap.Command(rest) return end
  app:Print("restart the game to finish the update: the dungeon maps come with it.")
end)
app:Command("settings", "settings", "this settings window", function() app:Open() end, { "options", "config" })
app:Command("save", "save", "write the data file now (reloads the UI)", function() ns.Save() end)
app:Command("pause", "pause", "", function() SetSharing(false) end).hidden = true
app:Command("resume", "resume", "", function() SetSharing(true) end).hidden = true

local function N(key) return function() return tostring(ns.Status()[key]) end end

app:Section("status", "Sharing game data", function(stack)
  UI.Header(stack, "Sharing game data", "While you play, it notes game facts for EverlookDB.com. Nothing to set up.")
  app:Widget(stack, "sharing")
  UI.Header(stack, "Added so far", "Everything in your data file, from all your play since you started.")
  UI.Stat(stack, "NPCs", N("npcs"))
  UI.Stat(stack, "Loot sources", function() local s = ns.Status(); return s.loot .. "  (" .. s.looted .. " times looted)" end)
  UI.Stat(stack, "Herbs, veins, chests", N("objects"))
  UI.Stat(stack, "Vendors", N("vendors"))
  UI.Stat(stack, "Trainers", N("trainers"))
  UI.Stat(stack, "Quests", N("quests"))
  UI.Stat(stack, "Where items came from", N("got"))
  UI.Stat(stack, "Beasts (hunters)", function()
    local beasts, tames, lore = ns.BeastStatus()
    if beasts == 0 then return "none yet" end
    return beasts .. "  (" .. tames .. " tames, " .. lore .. " Beast Lore reads)"
  end)
  UI.Stat(stack, "Since", function() local t = ns.Status().since; return t and date("%Y-%m-%d", t) or "-" end)

  UI.Header(stack, "Lately", "What was noted where, newest first.")
  -- whole lines that wrap: a place's line is far longer than a value column
  UI.Note(stack, function()
    local l = ns.RecentLines()
    if #l == 0 then return "Nothing new since you logged in yet." end
    return table.concat(l, "\n\n")
  end)
  UI.Note(stack, function()
    local _, g = ns.CoverageLine()
    if not g then return "" end
    return ("|cffe6e8eeWhere the NPCs are|r: %d on the map, %d roughly, %d in dungeons, %d only by zone, %d nowhere yet."):format(g.exact, g.approx, g.inst, g.zoneOnly, g.noLoc)
  end)
  UI.Note(stack, function()
    local p = ns.Problems()
    if #p == 0 then return "|cffe6e8eeProblems|r: |cff62cf88none|r" end
    return "|cffe6e8eeProblems|r: |cffef5d5d" .. #p .. "|r  " .. table.concat(p, "\n")
  end)

  UI.Header(stack, "Saving and uploading", "The game writes the data file only when you log out or reload.")
  UI.Stat(stack, "Changed since the last save", function() return ns.Status().unsaved .. " entries" end)
  UI.Stat(stack, "Last saved", function()
    local t = ns.Status().lastSave
    return t and date("%Y-%m-%d %H:%M", t) or "when you last logged out"
  end)
  UI.ButtonRow(stack, {
    { label = "Save now (reloads the UI)", width = 220, style = "accent", onClick = function() ns.Save() end,
      keywords = { "reload", "write", "upload", "file" } },
  })
  UI.Note(stack, "Then upload the file: the EverlookDB App (free, on everlookdb.com) uploads it by itself after you play, or upload it by hand on the site.")
  UI.CopyBox(stack, "The file", FILE)
  UI.CopyBox(stack, "Upload page", UPLOAD_URL)
end, { icon = "share" })

app:Section("records", "What it notes", function(stack)
  UI.Header(stack, "What it notes", "Game facts only, for drop rates, maps, vendors and quests on EverlookDB.com.")
  UI.Note(stack, "|cffe6e8eeLoot|r  what each mob dropped, what skinning and pickpocketing gave, and what came from herbs, ore veins, chests and fishing. Each corpse or node counts once, which is what gives drop rates.")
  UI.Note(stack, "|cffe6e8eeNPCs|r  name, level, type and family, rare or elite, skinnable, health per level, the zones and dungeons they are in, and where they stand. Exact positions are taken only when you are within about 10 yards; within about 28 yards a rough spot is noted apart.")
  UI.Note(stack, "|cffe6e8eeServices|r  flight masters, bankers, auctioneers, stable masters, innkeepers and trainers, and what each trainer teaches, for how much, from which level.")
  UI.Note(stack, "|cffe6e8eeVendors|r  what they sell, the price, the stack size and whether stock is limited (and how many at most).")
  UI.Note(stack, "|cffe6e8eeWhere items came from|r  when an item reaches your bags without a loot window: bought from which vendor, given by an NPC or on taking a quest, made by a craft or by using an item, or sent by an NPC's mail. What a clam, lockbox or other item opened from your bags held, and what disenchanting gave. Never trades, players' mail or the auction house.")
  UI.Note(stack, "|cffe6e8eeQuests|r  who starts and ends each quest and where, also for the quests an NPC offers that you don't take, the lowest level it was offered at, objectives and roughly where they moved forward, required items, rewards (items and currencies) and XP, and what handing it in actually gave you.")
  UI.Note(stack, "|cffe6e8eeXP|r  the XP a kill gave when you play solo.")
  UI.Note(stack, "|cffe6e8eeHunters|r  when you tame a beast: which beast it was and its level, and what the new pet knows in its first 30 seconds (its abilities and ranks, Faster or Slower Attack, attack speed, level, family, training points and diet). When you cast Beast Lore: the lines it adds to the beast's tooltip, the beast and its level. Never the pet's name. Kept as counts with the game version and the week, never the day or time.")
end, { icon = "database" })

app:Section("privacy", "Privacy", function(stack)
  UI.Header(stack, "Privacy", "Nothing about you is ever noted.")
  UI.Note(stack, "Never noted: your character, realm or account name, other players, chat, your gear or bags, or your pets' names.")
  UI.Note(stack, "Quest text the game fills in with your character's name is never saved. A player's corpse or your own name is never taken as the name of something you loot.")
  UI.Note(stack, "Your level is used only to note the lowest level a quest was offered at and the XP a kill or quest gave at your level.")
  UI.Note(stack, "Your settings (sharing on or off, the chat messages, quest item sparkles and the outline mode to give back, the window positions) are kept apart from the game facts; the site reads only the game facts.")
  UI.Note(stack, "Uploads are merged with other players' into drop rates and maps. EverlookDB doesn't keep the file itself or anything that identifies you. More on everlookdb.com/privacy.html.")
end)

app:Section("options", "Options", function(stack)
  UI.Header(stack, "EverlookDB window")
  UI.ButtonRow(stack, {
    { label = "Open EverlookDB", width = 200, onClick = function() if ns.Main then ns.Main.Open() end end,
      keywords = { "loot", "drops", "atlas", "dungeon", "quests", "browser", "main" } },
  })
  UI.Header(stack, "Dungeons")
  if app:GetSetting("dungeonmap") then app:Widget(stack, "dungeonmap") end
  if app:GetSetting("loottooltip") then app:Widget(stack, "loottooltip") end
  UI.Header(stack, "Chat messages")
  app:Widget(stack, "savedmessage")
  app:Widget(stack, "problemmessage")
  UI.Header(stack, "Quest items")
  app:Widget(stack, "sparkles")
  UI.Note(stack, "It switches the unit outline off (Graphics > Outline Mode), because the game only shows the glitter without it. Turning this off gives your outline mode back; restart the game if the glitter stays.")
end)

-- /edb, also /everlookdb. Before PLAYER_LOGIN there is nothing to show yet.
app:RegisterSlash("EVERLOOKDB", function() return not ns.Ready() end)
