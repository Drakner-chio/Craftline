# Changelog

## 0.3.11 – 2026-12-30

- **Find recipes** (new page, next to the writs): every recipe item with where it comes from – vendor, mob, dungeon boss, chest, quest or world drop, with the zone. By default only the ones nobody in your group knows yet; filters for profession, source and your own professions. For each: who already knows it, who could learn it, a map pin, "to a list" and – with Sideline installed – a farm guide for one recipe or the whole list. Needs QuestieDB (optional).

## 0.3.10 – 2026-12-27

- **Enchants by slot:** in the shop the "Slot" filter now works for enchants too – Bracer, Chest, Cloak, Boots, Gloves, Shield, Weapon, Two-hand weapon.

## 0.3.9 – 2026-12-26

- Fixed: after restarting the computer, long profession cooldowns could show about 50 days too much (e.g. Mooncloth "50d 4h"). Wrong times already saved are corrected automatically at the next login.
- Crafters page: every profession now has its own line, with its cooldowns next to it – nothing is cut off any more. Click one of your own professions to forget it, as before.
- The addon now shows up in its own category in the AddOn list, together with the author's other addons.

## 0.3.8 – 2026-12-22

- **Profession cooldowns.** Craftline now keeps track of the long profession cooldowns (transmutes, Mooncloth, Salt Shaker and any other cooldown of an hour or more) for every character of your account.
  - When one is ready again you get a chat line, a sound and a raid warning – also for your alts, at the next login if it got ready while you were away. Can be turned off in the settings ("Cooldown messages").
  - Transmutes that share one cooldown are shown as one.
  - The **Crafters** page has a new "Cooldowns" column: ready, or how long it still takes – for your characters and for the group's crafters.
  - On the product page each crafter shows whether their cooldown for that item is ready, so you can order from someone who can craft it right now.
  - `/crl cd` lists the cooldowns of all your characters.
  - Open each profession once per character so Craftline learns which recipes have a cooldown.

## 0.3.7 – 2026-12-21

- German clients that call the profession "Alchemie" instead of "Alchimie" are recognized as well.
- Collection lists: the last column is now called "Remaining".
- Smaller wording fixes in the German texts.

## 0.3.6 – 2026-12-19

- **Works with Sideline:** Sideline can put your wish list or the items a guide needs on a Craftline collection list ("Sideline: …"), and shows who in your group can craft an item. The list is shared with the group like any other.

## 0.3.5 – 2026-12-14

- The saved item data now keeps each item's tooltip text as well (read once per item and language).

## 0.3.4 – 2026-12-13

- **Writs are one-time quests now** (WoW Forever hotfix of December 8): Craftline no longer treats them as dailies. Each writ shows whether this character has **completed** it, how many of your alts have, and in the details who has completed it and who can **still use it**.
- Completed writs are read from the game at every login, so writs your characters finished before this version count too.
- The writ tooltip (bags, auction house) says who has completed it, for which of your characters it is still useful, or that none of them can use it any more – so you do not buy a writ you cannot hand in.
- Filter "Hide completed" (was "Hide handed in today").
- Rewards updated: 175 / 225 / 300 reputation for Journeyman / Expert / Artisan; each zone shows the reputation still open there.
- **Collection lists: choose whose bags count as "have".** New button next to "Add to list": "Have: everyone", "Have: 2 of 3" or "Have: off". Switch single players off if you do not want to use their mats, or switch "have" off for the whole list. It is your own view – the others keep their setting. Players who do not count are shown greyed out under "who has it".

## 0.3.3 – 2026-12-13

- **Craftsman's Writs** (new "Writs" link in the category bar): all 149 writs of WoW Forever – Journeyman, Expert and Artisan – with the item each one wants, its rank and profession.
  - **Where to hand them in:** grouped by the customer's zone (e.g. everything at Hastings in Deadwind Pass, near Karazhan), with customer name and coordinates where known. Pick a zone on the left to see only its writs.
  - **Does it pay?** Auction price of the writ, of the wanted item, and of its mats if someone in the group can craft it (* = crafting is cheaper), the two together, and a total per zone. Or sort by cheapest.
  - Filters: rank, profession, only what the group can craft, only writs you have (bags or accepted quest), hide writs already handed in today.
  - Per writ: who can craft the item, what you have in your bags, a **map pin** for the customer (TomTom if installed), put the item on a collection list, show it in the shop, order it from a crafter.
  - **No writ twice:** Craftline remembers which writs each of your characters handed in today and which ones they already own (bags, bank or accepted quest). The list shows "today", "alt today" and "have 2"; a filter hides everything you already have. The tooltip of every writ – also in the auction house – says whether it was handed in today, who owns it already and where the customer is.
  - Customers that are not known yet are **learned in the game**: when you accept a writ (quest marker) or hand it in (where you stand).

## 0.3.2 – 2026-12-11

- Collection lists: item names no longer start with stray letters ("ff", "00") – the quality colour code was doubled.
- Collection lists: prices in the table are shorter (gold and silver, or silver and copper) and no longer run into the next column; the number of crafters shows as "(2)".
- Per-player lists: lines show "–" instead of "done" while nobody is ticked.

## 0.3.1 – 2026-12-11

- **Lists per player:** switch a collection list to *Per player* and tick everyone who needs the items – quantities are per player and the list adds them up (e.g. 10 Stonescale Oil x 3 players = 30). Ticks are shared with the group; two players ticking at the same time both count.
- **Lists as text:** *Import / share as text* on the lists page. Paste a list to import it, or copy the chosen list to share it. One item per line: item ID, quantity, reason; a `key:` line makes the same list update instead of adding a new one.

## 0.3.0 – 2026-12-11

**Out of beta!** 🎉 Craftline is now a full release. Thanks to everyone in the group who tested the betas, crafted the first orders and found the bugs.

What Craftline does, in one breath: a shop for your group's professions – every recipe you can craft together, with pictures, categories, filters and mat prices, a cart, orders with delivery status, stars and reviews, a sales page for crafters, alts remembered, and everything synced with whoever is in your group right now. New in this version:

- **Collection lists** (new "Lists" link in the top bar): lists of what the group wants to gather, e.g. everything for the Tier 0.5 quest line. Several lists, each with a reason; every line has a quantity and its own reason.
  - **Who has what:** Craftline counts the listed items in bags and bank of all your characters and shares the totals, so everyone sees how many each player already owns and how far the list is.
  - Per line: auction price, mat cost and who in the group can craft it, and what the rest still costs (the cheaper of buying and crafting, marked with *).
  - **Order from a crafter** straight from a line: opens the product window with the missing quantity.
  - Add items by name or item ID (with suggestions), by shift-clicking an item anywhere while the lists page is open, or with the new *Add to a collection list* button in the product window.
  - Shared with the group like orders: everyone can add, change and remove lines; edits on different lines by different players are merged. Removed lists and lines are forgotten after 60 days.

- **Auctionator is no longer required.** Prices now come from whichever auction addon you have: Auctionator, TradeSkillMaster, Auctioneer, AHAtlas or Hammerprice. Each one is read through its own public API.
- New setting **Price source** (Esc → Options → AddOns → Craftline): pick which addon is asked first. The others fill in items it has no price for. Default: automatic.
- Vendor prices for mats (thread, dyes, flux …) are remembered whenever you open a merchant, so mat costs work even without any auction addon. TSM's vendor price is used too.
- `/crl version` lists the price addons found.

## 0.2.0-beta8 – 2026-12-08

- Internal changes for our group's companion tools. Nothing changes for you in the game.

## 0.2.0-beta7 – 2026-12-07

- Old recipe definitions from 0.1/0.2-beta2 (keys `e<recipe ID>` that no character refers to any more) are removed on load, which makes `Craftline.lua` a lot smaller

## 0.2.0-beta6 – 2026-12-07

- Internal changes for our group's companion tools. Nothing changes for you in the game.

## 0.2.0-beta5 – 2026-12-06

- **New product images:** no more bright image box. The icon sits on the card at its original size, with a soft glow and a thin border in its quality color (Common and Poor in a quiet gray). Same on the product page and in "Customers also ordered".

## 0.2.0-beta4 – 2026-12-06

New filters in the sidebar (scrolls with the mouse wheel):
- **Quality** (several at once, names and colors from the game)
- **Required level** from–to, plus "Up to my level"
- **Type** to match the view, e.g. cloth/leather/mail/plate or weapon types
- **Mat cost up to** (e.g. "5g")
- **Mats in bags**: only what you have all the mats for (bags and bank)
- **Reset filters** (category and search stay)
- **Crafter**: only what one player can craft (with count; • = in the group right now)
- **Slot**: head, shoulders, chest (robes included), hands … in body order
- **Can I wear it**: weapon and armor types of your class (mail/plate from level 40) and items up to your level
- A player who can craft something on main and alt is listed once (with the character they are playing right now) – before, they showed twice and "+1" on the card

## 0.2.0-beta3 – 2026-12-05

- Bigger images: cards 84 instead of 56 pixels, product window 168 instead of 110
- Header: the subtitle under the logo no longer overlaps the search box
- **ESC:** closes the product page first, the shop the next time
- **Shift + left click** on an item or recipe (profession window, bags …) puts its name into the shop search while the shop is open
- Mats in the product window: your own count right after the name, price in its own column (they overlapped before)

## 0.2.0-beta2 – 2026-12-05

- **Item images and names:** in the modern client Craftline read the wrong field (`productItemID` instead of `outputItemID`) and took every recipe for an enchant without an item – hence recipe icons (blue seal, "W") and recipe names like "Smelt Bronze" instead of the item's image and name. Now with item image, item name and the right category. The old entries are replaced the next time you open the profession window.
- "You can craft this yourself" without a name when it is the current character
- Mouseover in the category bar and header no longer covers the text
- **Easier to read:** Craftline's windows are always opaque now (before, they took over EllesmereUI's/ElvUI's transparency); gold and blue buttons with clear dark text and no outline
- Windows now sit above action bars, waypoints and unit frames (strata HIGH, product window above, review on top); a click brings a window to the front
- Filter check marks and the product's minus are a game texture or a plain character now (WoW's font lacked the characters and showed "?")

## 0.2.0 – 2026-12-05

New look in the style of an online shop (its own colors, no other brands).

- **Header** with logo, big search box, "Hello, <name> – My orders", Jobs, Crafters and **cart** with count
- **Category bar** under the header
- **Product cards** with a bright image box, stars, price, delivery line and "Bestseller" ribbon
- **Filters** on the left: professions, customer rating (4 stars & up), availability (Express only, Mine only); results line "1–8 of N results for …"; sort by bestseller, rating, mat cost, name
- **Product page** with big image, rating, bestseller rank, crafter choice, mats and **buy box** (price, delivery, quantity, mats mode, tip, note, "Add to cart", "Order now")
- **"Customers who ordered this also ordered"**
- **Cart** with subtotal and "Proceed to checkout" (turns every line into an order)
- **Delivery status bar** in My orders: Ordered → Accepted → Crafted → Received
- "Prime" is now called **Express** (the crafter is in your group right now)

## 0.1.0-beta2 – 2026-12-05

- **Fixed:** `Attempt to register unknown event "TRADE_SKILL_UPDATE"`. WoW Forever uses the modern profession window; the error stopped the event registration, so neither the scan nor the group sync ran. Craftline now only registers events the client knows.
- **Reading professions in the modern client** via `C_TradeSkillUI` (learned recipes, mats, enchants without an item). Other players' (linked), guild and NPC profession windows are not read.
- Items, spells and bag counts via `C_Item`/`C_Spell` (falling back to the old functions)
- **New: "Mine only"** in the shop – only what your own characters (alts included) can craft
- The product window says when you can craft it yourself
- The shop also works without a group, with everything Craftline has remembered; orders placed without a group are sent at the next group sync
- New profession: Inscription

## 0.1.0 – 2026-12-05

First version.

- **Shop** with every recipe the group can craft together: icons, categories, professions, search, sort by name, bestseller or mat cost
- **Express:** crafters who are in the group right now; filter "Express only"
- **Product page:** pick a crafter (or "anyone" = wish list), mats with Auctionator prices and a bag check, "I bring the mats" or "Crafter buys the mats", quantity, tip, note
- **My orders:** status, cancel, confirm receipt, stars and review
- **Jobs (seller side):** accept, decline, mats received, crafted, handed over; missing mats and shopping list
- **Crafters:** every player with characters, professions and recipe count; alts are remembered
- **Sync only in the group**, with everyone who is there right now; recipes and orders stay saved
- Gold and items change hands through the trade window as always
- Same look as Syncline/Sideline/Paceline (EllesmereUI, ElvUI, RestedXP theme), minimap button, addon compartment entry, settings page
