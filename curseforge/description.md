A World of Warcraft: Forever addon that notes what you see while you play, so EverlookDB.com can show where things are and what drops from what. It runs quietly in the background, with nothing to set up. `/edb` opens its window: what's recorded so far, saving and uploading, privacy and a few options.

## Dungeons

`/edb` shows every WoW Forever dungeon and raid, with three tabs for the one you pick.

- **Quests:** every quest for it as numbered steps, in the order to do them for your side, class and level: what to pick up and where, what to do inside, what to turn in, and what each quest gives. Steps tick off as you play.
- **Loot:** each boss, the trash mobs and the quest rewards, with how often each item drops. Show only what your class can use, one armor type or one slot. A tick marks what you already have.
- **Map:** the floor plan, with bosses, ways in and what your quests need. It also opens on the world map while you're inside.
- One search box finds dungeons and loot: `sfk`, `agility staff`, `vancleef`.
- Shift-click links an item in chat, Ctrl-click tries it on. Item tooltips say which bosses drop the item and how often.

Drop chances come from what players looted in WoW Forever, and every upload fills them in further. A `~` marks an estimate. Data from ForeverDB.net (https://foreverdb.net).

## What it records

- **Loot:** what each mob dropped (and in which dungeon), what skinning and pickpocketing gave, and what came from herbs, ore veins, chests and fishing. Each corpse or node is counted once, which is what gives drop rates.
- **NPCs:** name, level, type and family, whether they are rare or elite, whether they can be skinned, and where they stand.
- **Vendors and trainers:** what they sell or teach, the price, and whether stock is limited.
- **Where items came from:** bought from which vendor, given by an NPC or a quest, made by a craft, or what a clam or lockbox held. That fills in where recipes come from.
- **Quests:** who starts and ends each quest and where (also the quests an NPC lists that you don't take), the lowest level it was offered at, its objectives, roughly where you were when one moved forward, required items and rewards.
- **Reputation:** what gave reputation with each faction and how much (a quest, a kill, an item), and for Craftsman's Writs who takes each one, how many fit in a day and what the writ pouches hold.

## What it never records

Your character, realm or account name, other players, chat, your gear or bags. Your level is used only for the lowest level a quest was offered at and the XP a kill or quest gave.

## Commands

- `/edb`: the window
- `/edb loot`: dungeon loot; `/edb loot <words>` searches it
- `/edb quests [dungeon]`: a dungeon's quests, step by step
- `/edb map [dungeon]`: the map of its inside
- `/edb off` / `/edb on`: pause and resume recording
- `/edb save`: write the data file now (reloads the UI)
- `/edb status`: what was recorded lately, place by place
- `/edb help`: every command

## Sharing what you recorded

The free EverlookDB App uploads your file by itself after you play. Or log out (or `/reload`) so the game writes the file, then upload it on EverlookDB.com:

`World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\EverlookDB.lua`
