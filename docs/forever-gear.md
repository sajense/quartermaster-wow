# How gear works in WoW Forever

Notes for Quartermaster's design, December 2026 (Forever 1.60.1, launched
November 2026). Sources at the end; most are Icy Veins' Forever section.

## The game

- Classic's world (levels 1-60, the nine original classes, Classic dungeons
  and raids) on the modern (Midnight) client, with large reworks. Not a
  Classic Era client: the UI and add-on API are the modern ones.
- **No realms.** You pick a *ruleset* per character: Normal, PvP or
  Roleplaying (Hardcore later). Grouping is only within a ruleset; a
  character can't change ruleset.
- **Names have a surname.** Characters are "First Surname"; first names
  can repeat on one account. The API returns the surname where other
  clients return the realm (`UnitFullName`, `UnitName`).
- **Account-wide:** Legacy Points (account-wide talent-like perks earned
  by challenges), collections, transmog. A Warband (account) bank is
  *being considered*, not confirmed.
- **Mail** between your own characters: same region, faction and ruleset.
  Instant, 30 copper per attachment. A beta bug blocked mail between
  characters with the same first name.

## Classes

All nine classes are reworked with new talents and stronger spec
identities (Eclipse for Balance, Mutilate for Assassination, Lava Burst,
Penance, Survival as a real melee spec, and more). New race combinations
(Human Hunter, Undead/Human/Dwarf Paladin, Orc Mage, Troll Warlock, ...)
and a new race, the Skyborne, open to both factions. So gear wants are
per class *and* spec: one class can want different items per spec.

## Stats

- **Hit is one stat** for melee, ranged and spells (Classic had separate
  ones); **Crit** likewise. Matters most to hybrids (Retribution,
  Enhancement).
- **Expertise** is new: reduces the chance to be dodged or parried.
- **Weapon skill** still exists but items give far less of it (Edgemaster's
  Handguards: +7 in Classic, +1 in Forever); weapon-skill racials are
  gone or turned into crit.
- **Bonus healing also gives bonus damage** (one third of the healing
  value), so healer gear works for questing.
- Caster weapons gain spell damage and healing.
- **Situational stats:** bonuses that only apply in certain zones or
  against certain creature types (Undead, Worgen, Swine, forest areas).
- Primary stats as in Classic: Agility gives attack power, crit and dodge
  for agility users; Stamina is health. Icy Veins' leveling guides rank
  weapon damage first for melee, then hit/expertise, then the main stat.

## Items and where they come from

- **Itemization reworked:** every dungeon drop reviewed, familiar items
  kept, weak ones improved, hundreds of new items. Unique dungeon boss
  items are blue (rare); bosses drop a guaranteed blue. Some dungeon quest
  rewards were lowered from rare to uncommon during beta.
- **Hidden items:** about 40% of items (12,500+) shipped without stats and
  are revealed to everyone when someone first finds one. Tier 1/2 sets and
  many later dungeon and raid items started hidden.
- **Profession gear is strong** at every level: Leatherworking + Skinning
  and Tailoring + Enchanting are recommended for many specs; crafted
  pieces such as Devilsaur are BoE.
- **Set bonuses** improved (dungeon sets get real bonuses; Dungeon Set 2 /
  Tier 0.5 questline exists). **World epics** and **rare-spawn drops**
  reworked and expanded.
- **Sunken Temple class quests** (from level 50) give three rare items
  per class.
- **Pre-raid BiS lists** (Icy Veins, per spec) mix dungeon drops, Tier 0.5
  questline pieces, crafted items, reputation rewards, vendors (Pix
  Xizzix for Tarnished Undermine Reals) and enchants per slot. They
  differ from Classic lists: e.g. Marksmanship Hunter's Forever list has
  Black Dragonscale Helm, Mark of Fordring, Darkspear Epaulets (Darkspear
  Raiders exalted) and Heart of Wyrmthalak.
- **Faction matters.** Some list items are one faction's: Darkspear
  Raiders (Horde) and Theramore Expeditionary Force (Alliance) are the two
  sides of the new Darkspear Islands battleground, with mirrored rewards
  (Darkspear Epaulets / Theramore Epaulets). Tier 0.5 and other quests
  have faction givers or versions (Deliana in Ironforge / Mokvar in
  Orgrimmar; General Drakkisath's Demise / For The Horde!). Guides often
  list the Horde version.
- **Slots:** Forever's character sheet keeps Classic's ranged slot (bows,
  guns, crossbows, wands, thrown, and relics: librams, idols, totems) and
  an ammo slot.
- **Binding:** BoP (most boss drops and quest rewards), BoE (crafted gear,
  world drops, some trash drops), soulbound once equipped. Only unbound
  items move between characters.

## Hit chance in the client (checked in the 1.60.1 UI source and API docs)

- Forever's character sheet (`Blizzard_UIPanels_Game/Camelot/
  PaperDollFrameStats.lua`, the file Forever loads; the Mainline one is
  excluded) computes melee, ranged and spell hit separately:
  `GetCombatRatingBonus(CR_HIT_MELEE/RANGED/SPELL)` (from Hit Rating) +
  `GetHitModifier` / `GetRangedHitModifier` / `GetSpellHitModifier` (the
  rest: talents, race, buffs). It shows the highest, lists each in the
  tooltip, and adds a per-class note (`CR_<CLASS>_HIT_CAP_TOOLTIP`).
- `CR_HIT_MELEE = 6`, `CR_HIT_RANGED = 7`, `CR_HIT_SPELL = 8` are defined in
  Forever's `Camelot/PaperDollFrame.lua`.
- Pets inherit 100% of the owner's hit (comment and code in the same file).
- All of these are `SecretWhenUnitStatsRestricted`; `C_Secrets.
  ShouldUnitStatsBeSecret()` says when. `GetCombatRatingBonusForCombatRatingValue`
  converts a rating to % (not secret-guarded).
- The sheet refreshes on `COMBAT_RATING_UPDATE` and `CHARACTER_POINTS_CHANGED`
  (both in the docs).
- Not in the published source: the text of the global strings, including
  the item stat names for hit (`ITEM_MOD_..._SHORT`) and the cap notes, and
  whether any Forever item gives hit as an "Equip:" effect instead of Hit
  Rating. Quartermaster matches hit stats by name and counts "Equip:"
  effects with talents & other; both are in-game checks.
- Hit caps (5% same level, 8% raid bosses) come from guides, not Blizzard.

## The rest of the character sheet (checked the same way)

Forever's sheet (`Camelot/PaperDollFrame*.lua`): primary stats from
`UnitStat(unit, i)` (effectiveStat), attack power from `UnitAttackPower` /
`UnitRangedAttackPower` (base + buffs), crit from `GetCritChance` /
`GetRangedCritChance` / `GetSpellCritChance`, spell damage as the highest
`GetSpellBonusDamage(school)` for schools 2 to `MAX_SPELL_SCHOOLS` (7),
`GetSpellBonusHealing`, armor from `UnitArmor`. Its tooltips convert stats
with `GetAttackPowerForStat`, `GetRangedAttackPowerForStat`,
`GetCritChanceFromStat` and `GetSpellCritChanceFromStat` (fractions; the
sheet multiplies crit by 100), and 2 armor per Agility (a local constant).
`CR_CRIT_MELEE/RANGED/SPELL` = 9/10/11. All `SecretWhenUnitStatsRestricted`.
Quartermaster measures these on login, `COMBAT_RATING_UPDATE`,
`CHARACTER_POINTS_CHANGED`, `UNIT_STATS` (player), gear changes and leaving
combat, and saves per-point rates for alts. Talents that raise a stat by
a % are in "now" but not applied to the gear change.

## What the WoW Forever guides agree on (Forever sources only)

Checked across Icy Veins' Forever class pages, Method's Forever guides and
Conquest Capped's Forever hit cap guide (beta builds, Oct-Nov 2026):

- Hit caps differ by attack type: spells 4% against same-level enemies and
  17% against raid bosses; melee and ranged 5% and 8%. Dual-wield auto
  attacks miss far more (about 24% / 27-29%); special attacks use 8%.
  Forever removed the hidden 1% hit suppression (Classic needed 9%).
- Weapon damage is the top stat for hunters and physical damage dealers;
  for Marksmanship, Aimed Shot uses damage per hit, so slow weapons can win.
- Talents convert other stats: Careful Aim gives Marksmanship hunters
  1 melee and 1 ranged AP per Intellect.
- Gear shows hit and crit as percentages (0.1% steps).
- Expertise against raid bosses: 6.5% removes dodge (enough from behind);
  tanks in front also need 14% for parry.
- Fixed stat weights are unreliable; guides say to compare your own gear.
- Disagreement: Icy Veins' Marksmanship page says the pet doesn't benefit
  from your hit, its Survival page and Blizzard's character sheet code say
  it does (the code: pets inherit 100% of the owner's hit).

## What this means for Quartermaster

Done:
- From the guides: hit targets per attack type (4/17% spells, 5/8% melee
  and ranged), item units (rating or %) detected from your own gear, all
  five primary stats through the game's conversions (Careful Aim), weapon
  DPS first for melee and ranged, an expertise line for melee plans.
- Character sheet stats now and with the plan, talents included, with a
  setting to switch to item stats only.
- Hit chance, now and with the plan, against a target per plan, measured
  the way the character sheet does (talents included).
- Faction-only items: the bundled index carries the item data's faction
  flag; search hides the other faction's items and they can't be added.
- Ranged slot (18) with relics; 17 slots.
- Characters keyed by first name + surname, not realm; names shown with
  the surname when two share a first name.
- Mail only within the same ruleset and faction; otherwise the Warband
  bank, if it comes.
- Stat comparison uses the game's own stat names, so unified Hit,
  Expertise and Forever's new stats show as the game labels them.

Worth doing:
- **Per spec lists**, not just per character (a Feral druid's tank and cat
  lists differ).
- **Enchant per slot** on a wishlist entry, since BiS lists pair items
  with enchants.
- **Set bonuses:** a plain stat comparison misses them (Devilsaur 2-piece,
  dungeon sets); show set membership on the slot.
- **Situational stats** aren't in `C_Item.GetItemStats`; the tooltip shows
  them, so keep the full item tooltip on hover.
- **Hidden items:** an item nobody has found yet may have no name or stats
  in the client. Show "Item 12345" and redraw when the game learns it
  (`GET_ITEM_INFO_RECEIVED`, already handled). The bundled index can only
  hold what the game data exposes.
- **Don't trust Classic data:** loot tables, rarities and stats changed.
  The Adventure Guide search (live) is the right source for drops; an
  imported Classic-era sheet may be out of date.

## Sources

- [Choosing your class](https://www.icy-veins.com/wow-forever/choosing-your-main)
- [Itemization rework](https://www.icy-veins.com/wow-forever/news/wow-forever-is-completely-reworking-classic-itemization/)
- [Hidden items](https://www.icy-veins.com/wow-forever/news/wow-forever-hid-over-12500-items-from-dataminers-heres-whats-still-secret/)
- [Rulesets replace realms](https://www.icy-veins.com/wow-forever/news/rulesets-replace-realms-in-wow-forever-heres-how-it-works/)
- [Legacy system](https://www.icy-veins.com/wow-forever/legacy-system)
- [Account-wide banks could be coming](https://www.icy-veins.com/wow-forever/news/account-wide-banks-could-be-coming-to-wow-forever/)
- [Professions](https://www.icy-veins.com/wow-forever/professions-overview)
- [Combat Rogue leveling (stats)](https://www.icy-veins.com/wow-forever/combat-rogue-leveling)
- [Marksmanship Hunter gear](https://www.icy-veins.com/wow-forever/marksmanship-hunter-ranged-dps-pve-gear-best-in-slot)
- [Beta update notes, October 8](https://www.icy-veins.com/wow-forever/news/class-and-item-tuning-many-fixes-new-dungeon-xp-buffs-wow-forever-beta-update-notes-october-8th/)
- [Weapon skill in Forever (Warcraft Tavern)](https://www.warcrafttavern.com/forever/news/weapon-skills-in-world-of-warcraft-forever/)
- [Darkspear Islands reputation (Conquest Capped)](https://conquestcapped.com/guides/wow-forever/wow-forever-darkspear-islands-reputation/)
- [Bank alt and mail (guided.news)](https://guided.news/en/guides/wow-forever-bank-alt-mail-auction-house-best-city/)
- Forever's UI source (`forever` branch of Gethe/wow-ui-source): ranged and
  ammo slots in `PaperDollFrame.xml`, surnames in `NameUtil.lua`.
