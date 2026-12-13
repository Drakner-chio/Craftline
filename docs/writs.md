# Craftsman's Writs data (WritsData.lua)

The writ list in `WritsData.lua` was put together on 2026-12-11 from public sources:

- **Customers and zones:** the ConquestCapped writ guide
  (conquestcapped.com/guides/wow-forever/wow-forever-craftsmans-writs/, updated 15 Nov 2026):
  all 44 Journeyman writs, 54 of 60 Expert writs, 13 of 45 Artisan writs. Entries the guide only
  "reports" are marked unsure (last field `true`).
- **Writ item IDs:** 264012–264160, in blocks per rank and profession
  (Journeyman 264012–264055, Expert 264056–264115, Artisan 264116–264160).
  Quest ID = writ item ID − 169800.
- **Requested items:** item IDs from the wow-classic-items database (MIT, Nakroma); the Artisan
  writs without a known customer were looked up on the wowhead.com Forever quest pages.
  Some items are renamed in Forever but keep their classic ID (e.g. Catseye Draught = 10592,
  Draught of Detect Demon = 9233, Potion of Demonslaying = 9224).
- **Zones** are stored as classic uiMapIDs; the name is shown in the game's language.
  Riverglades (new in Forever) has no map ID yet – its English name is shown.

Customers that are still unknown (32 writs) are learned in the game: when a writ quest is accepted
(map marker of the quest) and when it is handed in (where the player stands, the NPC's name).
Learned places are stored in `CraftlineDB.writZones[writ] = { m, x, y, npc, t }`.
