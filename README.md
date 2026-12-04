# Quartermaster

Gear planning for World of Warcraft: Forever. Plan the gear you want for
each character (one plan or several: pre-raid, tank, leveling), see what
each plan does to your stats, where every missing piece comes from, and
which of your characters can use a bind-on-equip item you just picked up.

Class-neutral: any class, any spec, any goal. It's the best-in-slot
spreadsheet, inside the game, kept up to date by the game.

> **Early days:** not tested in game yet. See [docs/plan.md](docs/plan.md)
> and, for how gear works in Forever, [docs/forever-gear.md](docs/forever-gear.md).

## The window

`/qm` or the minimap add-on button opens it. Mouse and keyboard first;
works with a gamepad in Forever's gamepad mode too.

- **Top:** the character (any of yours, editable from any of them) and
  its plan. The plan menu makes a new plan from the gear you wear now, an
  empty one, or a copy to try changes on; rename or delete it there too.
  The bar shows how much of the planned gear you own.
- **Left:** a character page: the 17 slots around your character like the
  game's own (Ranged included), each showing the planned item, a check
  when you own it, "+2" for alternatives, and a red tint when that
  character can't use it. The slots and the character are the game's own
  character page pieces (gear slot frames, quality borders, the character
  scene with its race background and turn/zoom buttons). With "Preview
  this plan" ticked the character wears the plan's gear, like the
  dressing room; unticked, what you have equipped. Drop an item
  from your bags on a slot to plan it.
- **Gear tab** (opens first): the whole plan as a list, like the
  spreadsheet: each slot's planned item, whether you have it and where it
  comes from, slots still needed first. Click one to open its slot.
- **Slot tab:** search (type a name, or shift-click an item into the box;
  gear the character can't use is marked and listed last), the slot's
  planned item and alternatives, where to get it, what it changes
  against what you wear, its item set, and a note for the slot (the
  enchant, a reminder). "Use equipped" plans what you're wearing there
  again (the planned item stays as an alternative).
- **Stats tab:** laid out like the character page's stats (Weapons,
  Primary Attributes, Modifiers, Defense, with the page's own category
  bars and lines), each stat now, with the plan, and the change. First your hit chance, now and with the plan, against a
  target you choose; the planned value turns orange below the target and
  green once it's reached. Read from the game like the character sheet does, so
  talents, race and buffs count; the tooltip splits gear from talents and
  shows Blizzard's hit cap note. Targets follow the attack type (spells
  4% / 17%, melee and ranged 5% / 8%, per the WoW Forever guides); melee
  plans also get an expertise line against the bosses' 6.5% dodge. Then
  weapon DPS (melee and ranged plans) and your character sheet (Strength,
  Agility, attack power, crit, spell damage, armor, ...), now and with the
  plan: "now" is what the game shows, talents, race and buffs included;
  the plan adds the gear change on top using the game's own conversions
  (Agility to crit and attack power, rating to %). Stats for your hit type
  (melee, ranged or spell) are shown. Untick "Character page" (Stats tab,
  or Options > AddOns > Quartermaster) for what the gear alone adds up to.
  Click a stat to focus on it: focus stats stay on top. Item sets in the
  plan and worn now.
- **Farm tab:** every planned item you don't have yet, grouped by where it comes
  from (dungeon, quest, vendor, profession), biggest groups first, and
  what's waiting on your other characters.
- **Alts tab:** unbound gear you carry that another character wants, and
  gear waiting for you.

The look is Blizzard's own: the standard window, tabs and buttons, item
icons in action-bar frames, and the action bar's border art around the
slots.

## Features

- **Plans per character:** several named plans (the first is named after
  the character, more get a number: "Agas 2"), each with a planned item
  plus alternatives per slot, notes per slot and its own focus stats.
- **Stats planner:** item stats now vs with the plan (Forever's unified
  Hit, Expertise and the rest, with the game's own names). Set bonuses,
  procs and situational bonuses aren't item stats, so they're listed or
  left to the tooltip instead. Planned enchants are counted (see below).
- **Progress** like the spreadsheet, on a bar in the experience bar's
  style: "11 / 17 planned items owned (65%)".
  A slot counts when you own its planned item: equipped, in your bags or
  in your bank.
- **Search** by name, item link or ID. Boss drops come from the game's
  own Adventure Guide, so they match Forever's loot tables, with the boss
  and dungeon for each result. Other gear (quest rewards, vendor, crafted,
  world drops) comes from item names the add-on learns from the game in
  the background after you log in: the first time takes a few minutes and
  the window shows how far it is; then it's kept for the account.
- **Where to get it:** from QuestieDB's WoW Forever data, bundled with the
  add-on (see Credits): quest rewards with the quest's level (only your
  side's quests and vendors), vendors, creature and container drops, and
  world drops, for about 6,000 pieces of gear. On top of that, what WoW
  Forever itself shows you as you play: a vendor's gear, a quest's
  rewards, what you loot from a creature. **AtlasLoot Classic Forever** is
  optional: when it's installed, it adds crafting, reputation and PvP
  rewards. Shared by all your characters; plus your own notes.
  `/qm sources` shows what's known. Gathered into a farm list, by zone or
  dungeon.
- **Enchants:** a small enchant slot on the outer side of each slot that takes one
  (back, chest, wrist, hands, feet, main and off hand). Click it to search
  that slot's enchants by name or stat, like gear, and pick one for the
  plan, from the game's own enchanting spells (looked up in the
  background like item names; no other add-on needed); the Stats tab
  counts it, replacing what's on the gear now (read from the item's
  tooltip). What an enchant gives is read from the game's own spell text
  (English clients); procs and timed effects aren't counted.
  Only enchants that fit the planned item are offered. With the
  professions window open, an enchanter's known recipes are checked by the
  game itself (`C_TradeSkillUI.IsEnchantTargetValid`) against the items
  they own, and that verdict is kept. Otherwise the enchant's own name and
  description decide: "Weapon" on any melee weapon, "2H Weapon" only on
  two-handers, "Shield" only on shields. A planned enchant that no longer
  fits is shown in red and not counted.
- **On the map:** "Show on map" in the slot view (and `/qm map <item>`, or a
  Farm group) sets the game's own map pin on the source and shows the way.
  Where you saw the vendor, quest giver or creature yourself comes first;
  otherwise the place comes from QuestieDB's WoW Forever data, bundled
  with the add-on (see Credits): quest givers, vendors and creatures for
  over 5,000 pieces of gear, and the entrance of every dungeon and raid
  for its drops (WoW Forever's own maps and Adventure Guide show none).
  Your faction's vendor or quest giver is picked first.
- **Right-click a slot on the game's character page** to open Quartermaster
  on that slot; the slot's tooltip shows what's planned there.
- **Toast when you get a planned item** (looted, bought, from the mail),
  for you or for an alt ("Planned by <character>: Back", the name in its class colour). Click it to open
  that slot.
- **Can I use it?** For the character you're logged in as, the game says
  (weapon skills not learned yet included); for others, the class's armor
  and weapon types. Too low a level isn't "can't use": it shows the level.
- **Alts and BoE gear:** every character's plans and gear are saved
  account-wide.
  - Item tooltips say who planned it: "Planned by <character> (<plan>): Back".
  - Unbound gear another character wants, and how to send it (mail
    within the same ruleset and faction, otherwise the Warband bank).
- **Share** a plan as text: `/qm export`, then `/qm import <text>` on
  another character or for a friend.

## Terms

- **Planned item:** the item you're aiming for in a slot. Often a *BiS*
  (best in slot) from a guide, but a plan can be anything: levelling gear,
  a fire resistance set, what drops in tonight's dungeon. The rest are
  **alternatives**, in order, for while you farm it.
- **Owned:** you have the planned item: equipped, in your bags or in your
  bank.
- **BoP (Bind on Pickup):** soulbound as soon as it's looted. Most boss
  drops and quest rewards. Can't be passed to another character.
- **BoE (Bind on Equip):** tradeable until someone equips it, then
  soulbound. Crafted gear and world drops are often BoE. These are the
  items Quartermaster can send to your other characters.
- **Soulbound:** bound to one character for good. Quartermaster reads the
  game's own "bound" flag, so it never suggests passing on a soulbound item.
- **Faction items:** some rewards are one faction's (Darkspear Raiders for
  Horde, Theramore Expeditionary Force for Alliance, faction quest
  rewards). Search only offers a character its own faction's items.
- **Ruleset:** Forever has no realms; each character picks a ruleset
  (Normal, PvP, Roleplaying). Mail between your characters needs the same
  ruleset and faction.
- **Warband bank:** account-wide bank on the modern client, which takes any
  item that isn't soulbound. Blizzard has said it's considering it for
  Forever; Quartermaster uses it if it's there.

## Commands

| Command | |
|---|---|
| `/qm` | open or close the window |
| `/qm list [name]` | the active plan in chat (yours or another character's) |
| `/qm plans` / `/qm plan <name or number>` | list or switch plans |
| `/qm stats` | what the plan changes, stat by stat |
| `/qm add <item> [slot]` | plan it for its slot (shift-click an item to paste its link) |
| `/qm alternative <item> [slot]` | add it as an alternative |
| `/qm remove <item>` | |
| `/qm search <name>` | find items, with where they drop |
| `/qm where <item>` | where to get it |
| `/qm sources` | what has been learned about where gear comes from |
| `/qm map <item>` | its source on the map (dungeon entrance, vendor, quest giver) |
| `/qm note <item> <text>` | your own source note |
| `/qm compare <item>` | stat changes vs what you wear |
| `/qm alts` | BoE gear to pass on, and gear waiting on your alts |
| `/qm export` / `/qm import <text>` | share a list |

Slots can be named: `head`, `back`, `ring2`, `trinket1`, `mh`, `oh`, `ranged`, `libram`, ...

## Install

### Steam Deck (Decky Loader)

The Quartermaster Decky plugin installs the add-on and keeps it updated,
like Stormglass's and DeckHand's.

1. Install [Decky Loader](https://decky.xyz) if you haven't.
2. Quick Access (`...`) → Decky → gear icon → **General → Developer Mode** on.
3. **Developer** tab → **Install Plugin From URL**:
   `https://github.com/sajense/quartermaster-wow/releases/latest/download/quartermaster-decky.zip`
4. Open Quartermaster in the Decky menu, check your WoW folder is listed, and
   press **Install**.

### Manual install

1. Open the [latest release](https://github.com/sajense/quartermaster-wow/releases/latest)
   and download **`Quartermaster.zip`** under *Assets*.
2. Unzip it into WoW Forever's own `_forever_\Interface\AddOns` folder.
   - **Windows:** `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
3. Restart WoW or `/reload`.

## Development

```
lua addon/tests/run.lua                 # headless tests (Lua 5.1 or 5.3)
lua addon/tests/perf.lua                # timings on a big account (12 characters, 20k items)
luacheck addon                          # lint
python3 -m pytest tools/tests           # data tools
python3 tools/check_api.py <wow-ui-source>/Interface/AddOns/Blizzard_APIDocumentationGenerated \
    --ui-dir <wow-ui-source>/Interface/AddOns --flavor forever --client-version "1.60.1 (71139)"
python3 tools/build_items.py ItemSparse.csv --build "1.60.1 (71139)"   # bundled item index
texlua tools/build_questie.lua <QuestieDB checkout>                      # bundled sources (Data/Questie.lua)
```

CI runs all of these. `api-watch` checks the newest Forever client daily
and opens an issue if something Quartermaster uses changes.

## Credits

- **[Questie](https://github.com/Questie/Questie) and
  [QuestieDB](https://github.com/Questie/QuestieDB)** by the Questie team
  and contributors: where gear comes from, and where that is on the map
  (`Data/Questie.lua`, generated from QuestieDB's WoW Forever tables:
  quests, vendors, creature and container drops, NPC and object spawns,
  and dungeon entrances). Used under the GNU GPL v3, as the Questie team
  allows. Thank you.
- **[AtlasLoot Classic](https://github.com/Hoizame/AtlasLootClassic)**, when
  it's installed, for crafting, reputation and PvP rewards (read in game,
  not bundled).

## License

Quartermaster is free software under the GNU General Public License v3
(see [LICENSE](LICENSE)), so the bundled QuestieDB data can be shared under
the same terms.
