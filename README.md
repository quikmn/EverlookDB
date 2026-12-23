# EverlookDB

A World of Warcraft: Forever addon that notes what you see while you play, so EverlookDB.com can show where things are and what drops from what. It runs quietly in the background; there is nothing to set up. `/edb` opens its window: what's recorded so far, saving and uploading, privacy and a few options. Its Dungeons page shows every dungeon's quests step by step, what drops where, and a map of the inside.

## Dungeons

The Dungeons page of `/edb` has every dungeon and raid in WoW Forever at the left, the ones for your level first, and three tabs for the one you pick. Opened inside a dungeon, it starts on that dungeon. One search box finds dungeons (a name, a nickname like `sfk`, a level) and loot (a name, a stat, a kind like `staff` or `ring`).

- **Quests** (`/edb quests deadmines`): what to do for a dungeon as numbered steps, in the order to do them for your side, class and level: before you go, in the dungeon, after the run. A step says who and where, and **Map** puts the spot on your world map (and in TomTom). Click a step for the quest's goal, rewards, giver, turn-in and chain. Steps tick off as you play.
- **Loot** (`/edb loot`; `/edb loot vancleef` searches all loot): each boss, the trash mobs and the quest rewards, with the item's icon, quality, slot, stats and how often it drops. Show only what your class can use, one armor type or one slot. A tick marks what you already have (worn, in your bags, or in your bank once you have opened it). A yellow ! marks a boss one of your quests needs. Shift-click links an item in chat, Ctrl-click tries it on.
- **Map** (`/edb map brd`): the floor plan, with bosses, ways in and what your quests need. It also opens on the world map while you're inside a dungeon (untick **Show the dungeon's map on your world map** under Dungeons to turn that off).

Item tooltips everywhere also say which bosses drop the item and how often (untick **Show where an item drops in its tooltip** under Dungeons to turn that off). With EverlookDB Lockouts, a dungeon shows its runs this hour.

Drop chances come from what players looted in WoW Forever, the Collector's own uploads first. A `~` marks an estimate that hasn't been measured in WoW Forever yet, and `2 of 9` means too few kills to give a chance. The list grows with every upload. Data from ForeverDB.net (https://foreverdb.net).

## What it records

- **Loot:** what each mob dropped (and in which dungeon), what skinning and pickpocketing gave, and what came from herbs, ore veins, chests and fishing. Each corpse or node is counted once, which is what gives drop rates. Money from a corpse when only one was looted.
- **NPCs:** name, title, level, type and family, whether they are rare or elite, whether they can be skinned, maximum health per level, how they react to your faction, every zone and dungeon they are seen in, and where they stand. Exact positions are only taken when you are within about 10 yards of the NPC; within about 28 yards a rough spot is noted apart from them, only until an exact one is known. Where the game has no zone map, like the barn above the Deadmines, the spot is put on the map of the zone around it, when it is sure which one that is. Inside dungeons the game hides which creature is which, so a creature's level and whether it is elite or a boss are noted when you loot it. For beasts, how many spawns were seen at each level.
- **XP:** the XP a kill gave when you play solo (your level and the mob's level), and the XP a quest gave at your level.
- **Services and trainers:** flight masters, bankers, auctioneers, stable masters, innkeepers and trainers, and what each trainer teaches, for how much and from which level.
- **Vendors:** what they sell, the price, the stack size and whether stock is limited (and how many they had at once).
- **Where items came from:** when an item reaches your bags without a loot window, how it came: bought from which vendor, given by an NPC while you talked, given when you took a quest, made with a craft or by using another item, sent by an NPC's or the game's mail, or with nothing to explain it (then only the zone). What a clam, lockbox or other item opened from your bags held, and what disenchanting an item gave. Never trades, mail from players or the auction house.
- **Quests:** who starts and ends each quest and where (also the quests an NPC lists that you don't take), the lowest level it was offered at, its objectives, roughly where you were when one moved forward, required items and rewards (items, choices and currencies such as Merchant's Favor). For a few seconds after you hand a quest in, what you actually received: the currency amounts (so a bonus shows how often it comes) and the items the game's "You receive item" line names.
- **Reputation:** each reputation change: the faction, how much, your standing after it, and what caused it in the second or two around it (the quest you handed in, the creature that died, the item you used or the spell you cast out of combat, or only the zone). Also whether your race gets a reputation bonus (Diplomacy) and whether a reputation buff was on you. For Craftsman's Writs: which NPC took each writ and where, how many writs a character handed in in a day (a count, never a date), any message that refused one, and what a writ coin pouch or Sealed Writ gave when opened.
- **Hunters, when you tame a beast:** which beast it was and its level, and what the new pet knows in its first 30 seconds: its abilities, Faster or Slower Attack, attack speed, level, family, training points and diet.
- **Hunters, when you cast Beast Lore:** the lines Beast Lore adds to the beast's tooltip (abilities, diet, tameable and the like), the beast and its level.
- With every file: the game's language, the game versions you played on, when the addon started recording, and when you last opened each vendor and trainer. Tames and Beast Lore reads are counted per game version and week, never by day or time of day.
- A small self-check, so a game update that breaks something is noticed: whether the game's info works (yes or no), how many errors happened and of which kind with a short sample of each error text (never a name), and how complete the file is (how many NPCs have a name and a spot on the map).

## Seeing what was recorded

`/edb status` shows, in plain words, what was recorded lately in each zone or dungeon (NPCs, corpses and nodes looted, quests, vendors), where your NPCs are known to be (a spot on the map, a rough spot, a dungeon, or nowhere yet), and anything that went wrong. Run it right after a dungeon to see that the run was captured. `/edb errors` lists what went wrong, if anything. The list of places is kept with your settings and is never uploaded.

If something does go wrong while recording, the addon keeps going with everything else and says so once in chat (untick it under Options).

## Quest item sparkles

Forever's graphics presets turn off the glitter on quest objects you can loot. The Collector keeps it on (the game only shows it with the unit outline off, so it turns that off too). It's on by default. Untick **Show quest item sparkles** under Options, or type `/edb sparkles off`, and your outline mode comes back; restart the game if the glitter stays.

## What it never records

Your character, realm or account name, other players, chat, your gear or bags, and your pets' names. Your level is used only for the lowest level a quest was offered at and the XP a kill or quest gave. Nothing leaves your computer until you upload the file yourself (on the site or with the EverlookDB App).

## Commands

`/edb` (also `/everlookdb`) follows the same pattern as every EverlookDB addon:

- `/edb`: the window (also under Settings > AddOns)
- `/edb loot`: dungeon loot; `/edb loot <words>` searches all loot
- `/edb quests [dungeon]`: a dungeon's quests, step by step
- `/edb map [dungeon]`: the map of a dungeon's inside
- `/edb off` / `/edb on` (or `toggle`): pause and resume recording (`/edb pause` and `/edb resume` still work)
- `/edb save`: write the data file now (reloads the UI)
- `/edb status`: version, recording or paused, what was recorded lately place by place, and any problems
- `/edb errors`: what went wrong while recording, if anything
- `/edb sparkles off` / `on`: quest item sparkles
- `/edb savedmessage off`, or `/edb set savedmessage off`: change a setting; `/edb get` lists them
- `/edb search <words>`: open the window with its search box filled
- `/edb feedback`: a link for reporting bugs and ideas
- `/edb help` (or `/edb ?`): every command; `/edb version`

A mistyped command suggests the nearest one.

The game only writes addon data when you log out or reload. To write it now, use Save now in `/edb` or `/edb save` (it reloads the UI).

## Sharing what you recorded

Log out (or `/reload`) so the game writes the file, then upload this file on EverlookDB.com:

`World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\EverlookDB.lua`

## Install

With WowUp: *Get Addons* > *Install from URL* > paste this repository's GitHub URL. WowUp keeps it updated.

By hand: download the latest `EverlookDB-*.zip` from Releases and unzip it into `World of Warcraft\_forever_\Interface\AddOns\`.

## License

GPL-3.0-or-later (see LICENSE). Not affiliated with Blizzard Entertainment.
