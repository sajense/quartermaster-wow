# Quartermaster

Gear wishlists for World of Warcraft: Forever. Pick the item you want for
each slot, with backups, on every character. Quartermaster keeps track of
which ones you already have, what each would change compared with what you
wear, where to get it, and which of your characters could use a
bind-on-equip item you just picked up.

Class-neutral: any class, any spec, any goal (pre-raid, leveling, a
transmog set). It's a best-in-slot spreadsheet that lives in the game and
updates itself.

> **Early days:** not tested in game yet. See [docs/plan.md](docs/plan.md).

## The window

`/qm` or the minimap add-on button opens it.

- **Left:** your 16 slots, laid out like the character sheet, each with its
  pick and whether you have it (worn, in bags, in bank, on an alt). The bar
  on top is your progress. Drop an item from your bags on a slot to make it
  the pick.
- **Right:** the selected slot's pick and backups, where to get the pick and
  what it would change. Click a backup to make it the pick, right-click to
  remove it.
- **Search:** type a name, or shift-click an item into the box. Click a
  result to make it the pick, right-click to add it as a backup. "This slot"
  limits results to the selected slot.
- **Characters:** the button at the top left switches to any of your
  characters. Their lists can be edited from here too.
- **BoE for your other characters:** the button at the bottom lists unbound
  gear you carry that another character wants, and gear waiting for you.

Works with a gamepad in Forever's gamepad mode.

## Features

- **Wishlist per slot,** for every character: one pick plus backups in
  order, for the 16 gear slots. Rings, trinkets and one-handers fill the
  free slot on their own.
- **Progress** like the spreadsheet: "11 of 16 slots done (69%)". A slot
  counts when you own its pick: worn, in your bags or in your bank.
- **Search** by name, item link or ID. Boss drops come from the game's
  own Adventure Guide, so they match Forever's loot tables, with the boss
  and dungeon for each result.
- **Where to get it:** boss drops learned from the Adventure Guide, a
  bundled table for quests, vendors and crafting, and your own notes.
- **Compare** with what you wear: "+15 Agility, -2 Stamina", against both
  slots for rings and trinkets.
- **Alts and BoE gear:** every character's list and gear are saved
  account-wide.
  - Item tooltips say who wants it: "Wanted by Tank: Back, pick".
  - `/qm alts` lists unbound gear in your bags or bank that another of your
    characters wants and doesn't own yet, and how to send it (mail on the
    same realm and faction, otherwise the account bank).
  - A wishlist item sitting unbound on an alt or in the account bank shows
    as "on Tank".
- **Share** a list as text: `/qm export`, then `/qm import <text>` on
  another character or for a friend.

## Commands

| Command | |
|---|---|
| `/qm` | open or close the window |
| `/qm list [name]` | a wishlist in chat (yours or another character's) |
| `/qm add <item> [slot]` | make it the pick (shift-click an item to paste its link) |
| `/qm backup <item> [slot]` | add it as a backup |
| `/qm remove <item>` | |
| `/qm search <name>` | find items, with where they drop |
| `/qm where <item>` | where to get it |
| `/qm note <item> <text>` | your own source note |
| `/qm compare <item>` | stat changes vs what you wear |
| `/qm alts` | BoE gear to pass on, and gear waiting on your alts |
| `/qm export` / `/qm import <text>` | share a list |

Slots can be named: `head`, `back`, `ring2`, `trinket1`, `mh`, `oh`, ...

## Install

1. Open the [latest release](https://github.com/sajense/quartermaster-wow/releases/latest)
   and download **`Quartermaster.zip`** under *Assets*.
2. Unzip it into WoW Forever's own `_forever_\Interface\AddOns` folder.
   - **Windows:** `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
3. Restart WoW or `/reload`.

## Development

```
lua addon/tests/run.lua                 # headless tests (Lua 5.1 or 5.3)
luacheck addon                          # lint
python3 -m pytest tools/tests           # data tools
python3 tools/check_api.py <wow-ui-source>/Interface/AddOns/Blizzard_APIDocumentationGenerated \
    --ui-dir <wow-ui-source>/Interface/AddOns --flavor forever --client-version "1.60.1 (71139)"
python3 tools/build_items.py ItemSparse.csv --build "1.60.1 (71139)"   # bundled item index
```

CI runs all of these. `api-watch` checks the newest Forever client daily
and opens an issue if something Quartermaster uses changes.
