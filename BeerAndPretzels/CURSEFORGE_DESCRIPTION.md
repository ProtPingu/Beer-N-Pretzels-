# Beer And Pretzels 2.8.24

Beer And Pretzels is a lightweight encounter helper for WoW Forever. It brings mechanic notes, readable boss-cast alerts, learned timing estimates, and loot utilities together in one addon.

## Features

- Local callouts from boss yells, boss emotes, and readable boss cast-start events.
- A movable alert panel and boss cast bar with cast progress, a countdown, and interruptibility when the game exposes it.
- A cast-bar preview button in the main settings page, usable outside an encounter.
- An independently movable cast bar with a position lock and saved placement.
- Saved timing estimates learned from repeated, readable casts. Estimates show a confidence label and are not guaranteed predictions.
- Standalone raid mechanic notes for all 10 Molten Core bosses, all 8 Blackwing Lair bosses, Onyxia, 13 Hyjal Summit bosses, and five Barrow Deeps bosses. Molten Core and Blackwing Lair cast callouts are bundled and do not require DBM encounter modules.
- Configured boss-health phase alerts for Onyxia, Elder Tangleclaw, and The Wild King.
- A per-boss cooldown and reminder schedule, manual dispel/interrupt assignments, local mechanic notes, personal buff/cooldown checks, a ready check, and a click-to-mark raid bar. The route planner remains disabled.
- Content filters, alert themes, font and sound choices, panel sizing, and position controls.
- A tavern-themed loot journal with item icons, stat tooltips, and shift-click item links for chat. Onyxia's Lair, Barrow Deeps, and Hyjal Summit use WowTBC.GG loot tables, icons, and item stats. Rates unavailable at the source display as `TBD`; locally observed drops are included as well.
- A local roll session with sorted candidates, selectable winner confirmation for Loot Council decisions, and saved history. Players type `/roll`; the addon does not send prompts or distribute loot.

## Open the settings

Type `/mb` and choose the help shown by the addon, or use `/mb options` to open the main settings. You can also open **Game Menu → Options → AddOns → Beer And Pretzels**.

All settings are tabs on one Beer And Pretzels AddOns page:

- **Alerts:** alert sources, cast timing, boss-health alerts, alert-panel controls, and preview.
- **Filters:** mute callouts for selected dungeons or raids.
- **Look & Sound:** choose a theme, font, text alignment, and alert sound. Custom files belong in `Interface/AddOns/BeerAndPretzels/Media`.
- **Raid Route:** choose a roster and customize the route marker.
- **Mechanic Notes:** select a boss and review or display a mechanic note, with its local cast notebook.
- **More Raid Alerts:** optional interruptible cast warnings, encounter start/end notices, a configurable generic boss-health threshold, and a button to stage the latest alert in RAID chat for you to review and send manually.
- **Time-Lost Battalion callouts:** refreshed tank handoffs, ~45% commander joins, Chaos Brand fire placement, add handling, Boulder Toss, Arcane Bloom, and Prismatic Aegis guidance.
- **Consumables:** view larger class-aware raid consumable recommendations in a dedicated tab; choose your role and boss.
- **Dungeon Journal:** Shift-click an item to link it in chat or Ctrl-click to preview equippable items in the dressing room.
- **Journal & Rolls:** browse instances, bosses, and their drops; view published chances or `TBD`; track manual rolls.

Other shortcuts include `/mb filters`, `/mb look`, `/mb route`, `/mb notes`, `/mb loot`, and `/mb hide`.

## Rates and predictions

Cast estimates are based on repeated observations of readable boss casts. They can be wrong when an encounter changes phase or timing. The displayed chase-item rate is an approximate community estimate; other item rates are calculated from the addon’s recorded kills and loot events, so small samples can vary. Published tables supply item lists and some chances. Missing percentages display as `TBD`.

The addon uses normal game events and exposed UI data. It reads the combat log only if you turn on the optional combat log callouts and your game client allows addons to see it. It does not infer player position, announce to raid chat, automate rolls, or award items.



### Version 2.8.24

Fixed Raid Plan spacing and wrapped readiness labels. Repaired the secure click-to-mark buttons and raised their bar above settings panels. Automatic raid marking remains restricted by WoW, so every marker requires a click. Route planner remains disabled.
