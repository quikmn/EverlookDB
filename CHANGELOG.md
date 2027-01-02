# EverlookDB

## v0.22.0 (2027-01-02)
- Undermine Reals and the dungeon loot say where a figure comes from in words, without counts: "1 Real a kill (seen by players)", "about 7 Reals a run, partly verified", "Players got 3 Reals (not verified yet)". A quest's Reals say "seen by players" once at least 2 hand-ins gave the same amount, like on everlookdb.com.
- A drop that players saw but that has too few kills for a chance shows "seen" in the chance column instead of a count; its tooltip says "Drop chance not verified yet".

## v0.21.0 (2027-01-02)
- EverlookDB now notes what each dungeon boss kill gives in Tarnished Undermine Reals: the Reals that come in the seconds after the kill, or none. It tells your first kill of a boss since the daily reset from a later kill the same day, leaves out kills while you are at the 165 cap, and counts Reals from a quest you hand in at the same moment as the quest's, not the boss's. It keeps only the boss, the dungeon and the amounts. Which bosses your character killed today stays on your computer and is never shared.
- Undermine Reals in a dungeon's Loot tab now says how many of its bosses our players have confirmed ("about 9 to 10 Reals a run, 3 of 8 bosses seen") and lists each confirmed boss with what its first kill of the day gave and how often that was seen. A boss counts as confirmed when at least 2 players saw the same amount; the others still use the player guide's rule and say not verified.
- Telling a first kill of the day from a later one starts after your next game restart and the daily reset after it. Until then those kills are noted as "not known" and only count when they gave Reals.

## v0.20.0 (2027-01-02)
- Dungeons that pay Tarnished Undermine Reals (level 50 and up) have one more entry in the Loot tab, under the bosses: Undermine Reals. It shows about how many Reals a run pays, how many you have, and everything Pix Xizzix in Booty Bay (Stranglethorn Vale 28.5, 75.8) sells for them, with the price in Reals, about how many runs of that dungeon it takes, and "Buy now" when you have enough. The Map button puts Pix on your world map. My class, armor and slot work here too.
- The list at the left has an Undermine Real vendor page: all 36 items, the ones for your class first, the dungeons that pay the most, and Pix Xizzix's quests that give or take Reals.
- How many Reals a dungeon pays comes from a player guide (1 per boss, 2 to 3 from the last boss, once a day). Our players haven't confirmed it yet, so the page says "about" and "not verified". Prices are what our players saw at the vendor; nine class belts nobody has seen yet show ~100, the price of the other belts.
- The loot lists are up to date with what players looted since 8 December.

## v0.19.2 (2027-01-01)
- Where an item drops is now part of the EverlookDB block on the item tooltip instead of a loose line under the game's lines (and under a bag addon's): "Drops from Grubbis, Gnomeregan  4%". Without Shift the best place shows; with Shift up to 3 places under "Comes from". This needs one of the EverlookDB addons that carry the shared tooltip layout (Auctions, Crafting, Inventory and others); without one the lines are as before.

## v0.19.1 (2027-01-01)
- Your data file gets a random name the first time you log in with this version. Before, a data file copied into a second account was taken for the same file, so each account's upload replaced the other's on everlookdb.com and only one of them counted. Now both count.

## v0.19.0 (2026-12-23)
- Dungeons is one page now, with three tabs: Quests, Loot and Map. Before, the dungeon quests and maps were in the EverlookDB Quests addon and only the loot was here.
- Quests lists everything to do for a dungeon as numbered steps in the order to do them, for your side, class and level: before you go, in the dungeon, and after the run. Click a step to see the quest: its goal, what it gives, who starts and takes it, and its chain. Map puts the spot on your world map. The steps tick off as you play.
- Loot has the quest rewards too, as one more entry under the bosses. A yellow ! marks a boss one of your quests needs.
- Map is the floor plan of the dungeon with its bosses, ways in and your quests. It also opens by itself on the world map while you're inside (Options > Dungeons turns that off).
- One search box at the top left finds dungeons and loot. The Loot tab has its own box for that dungeon's loot.
- With EverlookDB Lockouts installed, a dungeon shows how many runs you've had this hour.
- /edb quests [dungeon] and /edb map [dungeon] open those tabs. /edb loot works as before.
- If you have EverlookDB Quests, its page is in the list at the left, right under Dungeons.
- Caves and buildings in front of a dungeon, like the barn in Moonbrook or the caves before Wailing Caverns and Maraudon: what you see there is now noted on the zone's map. Before, it was only noted as somewhere on the continent.
- Quests: when you talk to an NPC or click a notice board, the quests it offers are noted too, also the ones you don't take. A quest that starts from an item now notes the item.
- Quests: roughly where you stand when an objective moves forward is noted (a kill, a looted item, something you use), on a 1% grid of the zone map.
- Trainers whose list loads slowly are read when it's there. Show what you already know in the trainer's window and those lines are noted too.
- One damaged value in the saved data no longer stops anything else from being noted or shown.

## v0.18.0 (2026-12-18)
- Dungeons: the box at the top left now finds a dungeon. Type a name, a nickname like sfk or brd, a level like 30, or "raid", and the list shows only those. Enter opens the first one.
- Searching loot has its own box now, right over the loot. It still searches every dungeon by name, stat, kind, nickname and level.

## v0.17.10 (2026-12-08)
- Windows no longer jump. Dragging or resizing the /edb window now simply follows your mouse: no snapping to an edge, no hopping around afterwards. Every other EverlookDB addon window moves the same way now.
- If a window ever moves on its own again, type /edb debug moves. It shows what moved it, so we can fix it for good.

## v0.17.9 (2026-12-08)
- Moving the /edb window no longer makes it snap to the side or the top: it now simply follows your mouse and stops at the edge of the screen.

## v0.17.8 (2026-12-08)
- Esc inside an addon's page in this window now takes that page's own step back first, like closing a picker or clearing a filter, before the window closes.

## v0.17.7 (2026-12-08)
- There is always a way back now. While a tab of one of your addons is open in this window, an Overview link at the top right takes you back to that addon's front page. Clicking the addon in the left column does the same.
- Esc in a window that took this one's place, like the settings, brings you back here instead of closing everything. The back link at the top still works, and the X still closes.
- Esc during a loot search ends the search and shows the dungeon you were on, instead of closing the window. The search box also has an x for that.
- The Loot tab now leaves a search and shows the dungeon's loot.
- Hid an addon under More from us? "Show hidden" in that list puts them back.
- Drop-down lists close on Esc, also while you are typing in a search box, and "Click again" buttons let go on Esc.

## v0.17.6 (2026-12-08)
- On smaller game windows, the window could grow as tall as the whole screen, and then every pull snapped it back to the top. It now always leaves room above and below, so it moves freely, and you can't resize it past the screen either.

## v0.17.5 (2026-12-08)
- The window no longer jumps up when you start dragging it. When it got bigger, its bottom could end up below the edge of the screen and the game pushed it back up at the first pull. It now stays fully on screen whenever its size changes.

## v0.17.4 (2026-12-08)
- The window keeps one size on every page, so it no longer gets wider or narrower as you click between Dungeons and your addons. It is a little narrower than Dungeons used to be.
- Drag the bottom right corner to resize it; it keeps the size you leave it at.

## v0.17.3 (2026-12-08)
- Clicking an addon in the left column now only opens its page. It no longer clicks the page's first tab for you, which could unlock your chat or open Copy chat. The tab you used last opens again.

## v0.17.2 (2026-12-08)
- Moving the window by its top bar no longer makes it jump to the side or the top of the screen and get stuck there.
- The text over the addon pictures at the top of each page is easier to read: a darker shade behind it, a shadow and a lighter grey.

## v0.17.1 (2026-12-08)
- Dungeons has a picture across the top: a party walking into a torch-lit dungeon at night. Your addons’ pages in this window show their own picture behind the title.

## v0.17.0 (2026-12-08)
- A slim title bar across the top of the window, the same as in all our addons: drag it to move the window; the gear and close sit on the right. The window is a little shorter.
- Dungeons: Loot and Quests are now tabs over the right side, like an addon’s page, with how many quests you can do something about right now.

## v0.16.0 (2026-12-08)
- Each addon’s page in the EverlookDB window now has tabs across the top, and a tab shows that part of the addon right there in the window: Auctions’ gold and deals, Crafting’s guide and queue, your Quest log, your pet, your macros and more. No more windows piling up.
- One window at a time: when one of our windows opens another, the new one takes the same spot, with a “‹ EverlookDB” link at the top to go back. Closing it just closes it.
- Slimmer: a narrower list on the left and a narrower window on an addon’s page; it only grows when a page needs the room.
- A dash of colour: each addon has its own colour on its icon, and the page you’re on is lit in gold.
- EverlookDB Quests’ dungeon quests now open here, on the dungeon you asked for, at its Quests.

## v0.15.0 (2026-12-08)
- The EverlookDB window is now home to all our addons. On the left, under Dungeons, “Your addons” lists the ones you have: click one for its page, with one-click shortcuts into it, a status line (like how fresh your auction prices are) and its settings.
- “More from us” (folded away) lists the ones you don’t have, with a line on what each does and where to get it. Hide any you’re not interested in. One you’ve turned off gets a Turn on button.
- A key binding for the EverlookDB window: Key Bindings > AddOns > EverlookDB.
- Restart the game after this update (it adds a file).

## v0.14.1 (2026-12-08)
- Dungeon quests: click a quest to unfold it: what to do, where it starts and ends, and the whole chain with where you are in it.
- Quests ready to turn in say who to bring them to, and the Map button takes you there. A Show button opens the quest in your quest log, and quests in your log show your progress.
- Quests started by an item now say so, and who drops it (The Powers Below: a book from the Twilight cultists in Darkshore).
- Quests that aren't in WoW Forever (like The Heart of the Void in Blackfathom Deeps) are gone from the list.

## v0.14.0 (2026-12-08)
- `/edb` now opens EverlookDB's own window: dungeons and raids, their loot, and now their quests too.
- Each dungeon has a Quests entry with how many you can do now. It shows every quest for your side and class: pick up, in your log or ready to turn in, who gives it and where, which step of the chain you're on, and a Map button that puts the spot on your map (and in TomTom). The entrance is one click away too.
- Sharing game data with EverlookDB is now a quiet line at the bottom of the window. Click it, or the gear, for the settings: turn sharing on or off, see what you've added so far, and save.
- Simpler words everywhere. Restart the game after this update (it adds files).

## v0.13.0 (2026-12-08)
- Dungeon loot: a much better search. Look up items by stat ("agility staff", "spell power ring": most of that stat first), by kind (staff, mail, ring, 2h, recipe), by dungeon nickname (sfk, brd, zf) and by level ("ring <25"). Each item shows its stats.
- Fresh loot data, with more of what players saw drop.

## v0.12.0 (2026-12-05)
- Now also records reputation changes, so EverlookDB can show how to gain each reputation: the faction, how much, and what gave it (a quest, a kill, an item you used). For Craftsman's Writs it also notes who takes each writ and where, how many you can hand in a day, and what the writ coin pouches and Sealed Writs hold.
- Restart the game after this update (it adds a file). Until you do, it keeps recording as before.

## v0.11.0 (2026-11-28)
- NPCs you only see from a distance (their nameplate shows, but you never walk up to them) now get a rough spot on the map, so EverlookDB.com can show where they are. A closer sighting always replaces it.
- A `/reload` is enough after this update.

## v0.10.3 (2026-11-27)
- Quest rewards in currencies (like Merchant's Favor) are recorded again.
- Opening a clam, lockbox or bag of goods, disenchanting, and items you make by using another item are now recorded when you click them in your bags.
- "Last saved" in the settings shows your latest logout or reload, not only the last time you pressed Save now.
- A `/reload` is enough after this update.

## v0.10.2 (2026-11-27)
- Whichever window you click now comes to the front.

## v0.10.1 (2026-11-26)

- Each upload says when you were last in game, in which region and on which game version, so EverlookDB.com's status page can show the game is up even when nobody scans the auction house. A `/reload` is enough after this update.

## v0.10.0 (2026-11-26)

- The Collector now notes where you got an item when no loot window shows it: bought from which vendor, given by an NPC or when you took a quest, made with a craft or by using another item, or sent by an NPC's mail. Many recipes on EverlookDB.com still say "source unknown", so every upload helps fill them in.
- What a clam, lockbox or other item from your bags held is counted, and what disenchanting gave.
- Vendors that sell something in limited stock (often recipes) note how many they had at once.
- Dungeon loot (`/edb loot`): a wider window with wider columns, boss names in full when you hover them, and search results on three lines.
- Trades, mail from players and the auction house are never noted. A `/reload` is enough after this update.

## v0.9.1 (2026-11-26)

- The window's Status page shows the places you recorded in lately, where your NPCs are and any problems in full, instead of cutting each line off at the window's edge.

## v0.9.0 (2026-11-26)

- Dungeon loot: `/edb loot` shows what drops where in every WoW Forever dungeon and raid, boss by boss and the trash mobs, with how often it drops. Search all loot at once (`/edb loot vancleef`), show only what your class can use, one armor type or one slot, and see a tick on what you already have. Shift-click links an item, Ctrl-click tries it on. Opened inside a dungeon, it starts there. Also under Dungeon loot in `/edb`.
- Item tooltips say which bosses drop the item and how often. Untick it under Dungeon loot if you'd rather not.
- Drop chances come from what players looted in WoW Forever; `~` marks an estimate, and `2 of 9` means too few kills for a chance yet. Every upload fills it in further. Data from ForeverDB.net (https://foreverdb.net).
- Restart the game after this update (it adds files).

## v0.8.2 (2026-11-24)

- `/edb status` lists as problems only what needs your attention. Things that were merely left out, like a loot window the game was too slow to show, are plain notes.
- The window opens quickly with a big data file.

## v0.8.1 (2026-11-24)

- Opening a clam, lockbox or other container from your bags is no longer reported as a loot window that couldn't be read.

## v0.8.0 (2026-11-24)

- `/edb status` now shows what was recorded lately in each zone or dungeon (NPCs, loot, quests, vendors), where your NPCs are known to be, and any problems in plain words. Check it right after a dungeon run. The window shows the same.
- Nothing is lost when the game is slow or hides something: a loot window with an item still loading is read again a moment later, vendor and trainer lists keep what was already known, and quest objectives that had not loaded are filled in from your quest log.
- One thing going wrong no longer stops the rest. The addon counts what went wrong and by which part (`/edb errors`), and says so once in chat.
- Creatures you fought but never stood next to get a rough spot on the map.
- Kill XP is noted even when the game hides the creature's level during the fight.
- A damaged data file is mended when you log in instead of breaking the addon.
- If you change the game's language, names are recorded again in the new language and your counts stay.
- Restart the game after this update (it adds files). Until you do, it keeps recording as before.

## v0.7.0 (2026-11-24)

- Dungeons: creatures and their loot now note which dungeon they are in, so EverlookDB.com can show them on the dungeon's page. When you loot a corpse, its level and whether it is elite or a boss are noted too.
- No more hidden errors inside dungeons from nameplates the game keeps private.
- Creatures you pass within about 28 yards get a rough spot on the map when no exact one is known yet.
- "Level ??" is no longer taken for a creature's title.

## v0.6.2 (2026-11-22)

- Quest item sparkles: the glitter on quest objects you can loot stays on, even after a graphics preset turns it off. On by default; untick it under Options or type /edb sparkles off.

## v0.6.1 (2026-11-21)

- Safer counting after the latest WoW Forever update: a creature, corpse or node is never counted twice.
- A small health check at login notes whether the game's info works, as yes/no answers only. It never saves a name or realm.

## v0.6.0 (2026-11-21)

- Quests: currency rewards such as Merchant's Favor are noted, and bonus rewards show how often each amount comes.
- Loot: fixes for skinning and pickpocketing counts, and chests or nodes no longer take the wrong name.
- Vendors: prices in currencies such as Merchant's Favor now show on the site.
- Quests: hand-ins note the quest's name, and a merchant purchase right after a hand-in is no longer counted as a reward.
- Privacy: NPC titles that name an owner, saved by versions before 0.2.0, are removed from your data file.

## v0.5.0 (2026-11-20)

- Spawn maps on the site are more accurate: standing next to a creature counts once, not every second.
- Lighter while you play, and vendor lists are read only once.
- Quest hand-ins no longer cause an error when the game hides their XP or money.
- Softer colours and cleaner edges in the settings window.
- Now listed as "EverlookDB Collector: loot, NPCs, quests" in the AddOns list.

## v0.4.1 (2026-11-18)

- Settings: an AI help button copies a description of every setting for an AI assistant, and `/edb apply` runs the commands it gives back.

## v0.4.0 (2026-11-18)

- Hunters: records what a freshly tamed pet knows and what Beast Lore shows, so EverlookDB can tell every hunter which beast teaches which rank.

## v0.3.0 (2026-11-18)

- Chat commands now follow one pattern across all EverlookDB addons: `/edb help` (or `?`) lists them; `/edb on`, `off` and `toggle` resume and pause recording; `/edb get` and `/edb set <setting> <value>`; `/edb search <words>`; `/edb status` and `/edb version`; a mistyped command suggests the nearest one. `/edb pause`, `/edb resume` and `/everlookdb` still work.
- The settings window has a search box at the top: type to find any setting.

## v0.2.0 (2026-11-17)

- Privacy: a creature's title line that names its owner ("Bob's Companion") is never saved, and companions and other players' pets are not recorded at all. A quest title holding your character's name is not saved when you hand the quest in either (it already wasn't when you took it).
- Settings left from the removed save pop-up are cleared from your settings.
- World-object names: reading the tooltip no longer trips over values the game hides in combat and instances.
- The "Save EverlookDB data" button no longer pops up in the middle of the screen after a loading screen (it couldn't be dismissed). Save whenever you like with Save now in /edb or `/edb save`; logging out saves too.

- `/edb` opens a window: recording or paused (with a Pause button), everything recorded so far, how much is unsaved and when you last saved, a Save now button, where the data file is and where to upload it, what it records, its privacy rules and options. Also under Settings > AddOns. The old chat summary is `/edb status`. New option: the "data saved" chat line. Your own settings (pause included) are now kept apart from the recorded data. `/edb feedback` opens in the addon's own small window instead of a game pop-up.
- Quest text that holds your character's name (the game fills it in for some quests) is no longer saved, and neither is a quest's objective paragraph; what older versions saved of it is removed from your data file. The site shows the quest texts from the game data instead. A player's corpse is never taken as the name of an object you loot next.
- `/edb feedback` shows a link for reporting bugs and ideas.
- The window counts your totals once instead of once per line, so it opens faster with a big data file.
- The "Save EverlookDB data" button after a loading screen always stays its full 30 seconds.
- Settings window: Escape closes an open dropdown list first, then the window; Escape in a text box puts the old text back; a number typed next to a slider snaps to the slider's steps; a Delete or Reset that asks for a second click no longer forgets it early.

## v0.1.3 (2026-11-14)

- Notes more for EverlookDB.com: the XP from kills (when you play solo) and from quests, which NPCs are flight masters, bankers, auctioneers, stable masters, innkeepers or trainers, which spells each trainer teaches, every zone an NPC is seen in, and NPC health per level.

## v0.1.2 (2026-11-14)

- Its own icon in the addon list: the EverlookDB mark.

## v0.1.1 (2026-11-14)

- Now shown as EverlookDB Collector. The folder and your saved data are unchanged.
- Licensed GPL-3.0-or-later.

## v0.1.0 (2026-11-13)

- First release. Notes loot, vendors, quests and where NPCs and nodes are while you play, for EverlookDB.com. It saves nothing about you or your character.
- `/edb save` saves what's been noted so far. After a loading screen, if more than 20 minutes are unsaved, a button offers to save in one click.
