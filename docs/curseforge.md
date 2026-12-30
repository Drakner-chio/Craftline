![Craftline – everything your group can craft, one shop](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-1.jpg)

## Your group's crafting shop

**Craftline** turns your group's professions into an in-game online shop. Every recipe anyone in your group can craft – alts included – shows up as a product with picture, price and rating. Pick what you want, choose a crafter, order it, and follow it from *ordered* to *received*. Crafters get a page of their own with incoming orders, missing mats and a shopping list.

Just a bit of fun for your group: trading stays in the normal trade window, nothing is automated.

### The shop

- **Product cards** with the item's picture, name in its quality colour, star rating, mat cost and a delivery line
- **Search** at the top, **category bar** below: weapons, armor, consumables, enchants, bags, trade goods …
- **Sort** by bestsellers, rating, mat cost or name – the most ordered item of each category gets a **Bestseller** band
- **Express**: the crafter is in your group right now
- **Shift-click** an item or recipe anywhere (professions window, bags) while the shop is open to search for it

### Filters

![Find it fast, even on your alt](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-5.jpg)


- Profession and **crafter** (a single player)
- **Rarity** – several at once
- **Required level** from–to, or *up to my level*
- **Type** (cloth, leather, mail, plate, weapon types …) and **slot** (head, chest, hands …)
- Customer rating 4 stars and up
- **Mat cost** up to an amount
- **Express only**, **only mine**, **mats in my bags**, **usable by me** (your class's weapon and armor types, up to your level)

### Product page

![Pick a crafter, order, done](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-2.jpg)


- Big picture, rating, bestseller rank, which of your own characters can craft it
- **Pick a crafter** – with stars and Express – or send a **wish to anyone** who can craft it
- **Mats** with auction prices and how many you already have
- **Buy box**: *I bring the mats* or *crafter buys the mats*, quantity, tip, a note for the crafter
- **Add to cart** or **order now**
- *Customers who ordered this also ordered …*

### Cart and orders

![From ordered to received](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-3.jpg)


- **Cart** with subtotal and checkout – every line becomes an order
- **My orders** with a delivery bar: ordered → accepted → crafted → received
- Cancel, confirm receipt, give **1–5 stars** and a short review

### For crafters

![Your orders, your mats, your stars](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-4.jpg)


- **Sales**: orders for you and wishes you can craft – accept, decline, mats received, crafted, handed over
- See which mats you're missing and a **shopping list** for everything you buy yourself
- Your rating from all your customers
- A chat line when a new order comes in (can be turned off)
- **Profession cooldowns**: transmutes, Mooncloth, Salt Shaker … for all your characters. A chat line, sound and raid warning when one is ready again – also for your alts. The Crafters page and the product page show who in the group has their cooldown ready.

![Every writ. One trip per zone.](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-6.jpg)

### Craftsman's Writs

- All 149 writs of WoW Forever with the item each one wants, **grouped by where the customer is** – plan one trip per zone
- Auction prices for the writ, the item and its mats: see at a glance whether a writ pays off, with a total per zone
- Filters for rank, profession, what your group can craft, your own writs and writs you have completed
- **Never buy a writ twice:** every writ can be completed once per character – see which ones each of your characters has completed, who can still use one and who already owns it – right in the list and in the writ tooltip at the auction house
- Map pin for the customer; unknown customers are learned when you accept or hand in a writ

### Find recipes

- Every recipe item of WoW Forever – patterns, plans, formulas, schematics – with **where it comes from**: vendor, mob, dungeon boss, chest, quest or world drop, with the zone
- **Only the ones nobody in your group knows yet** (your twinks included), by profession and source, and who could learn it
- Map pin to the vendor or the mobs, put it on a collection list – and with **Sideline**, a farm guide for one recipe or the whole list: vendors and mobs on the shortest way, dungeon bosses as a note
- Needs **QuestieDB** (optional – without it the page just says so)

![Gather it together.](https://raw.githubusercontent.com/Drakner-chio/Craftline/main/docs/images/craftline-7.jpg)

### Collection lists

- Lists of what your group wants to gather – e.g. everything for the **Tier 0.5 quest line** – with a reason per list and per line
- **Who has what**: Craftline counts bags and bank of all characters, everyone in the group sees everyone's counts
- Per line: auction price, mat cost and **who can craft it**, and what the rest still costs (the cheaper of buying and crafting)
- **Order** craftable lines from a crafter with one click
- Add items by name or item ID, by **shift-click** on any item, or with *Add to a collection list* on a shop item
- Shared with the group – everyone can add and change lines
- **Per player**: tick who needs the items, quantities add up per player
- **Import and share as text** – paste a list from a chat or a guide, copy yours to share it

### Alts and syncing

- Open each profession window once per character – Craftline remembers the recipes of **every character, alts included**
- A player who can craft something on his main and an alt is listed once, with the character he's on
- Syncs **only within your group**, with everyone in it right now: recipes, orders, ratings
- Works **solo** too: the shop shows everything Craftline remembers, and orders placed alone are sent at the next group sync
- German and English clients in one group work fine

### Looks like your UI

- Its own shop look in Craftline blue and WoW gold, windows always opaque
- Fonts and buttons follow **EllesmereUI**, **ElvUI** or the **RestedXP theme**, like Syncline, Sideline and Paceline
- **ESC** closes the product page first, then the shop
- Minimap button (left-click: shop, right-click: sales), entry in the minimap's addon menu, settings page (*Options → AddOns → Craftline*)

### Commands

`/craftline` or `/crl` – shop · `/crl <text>` – search · `/crl orders` · `/crl sales` · `/crl crafters` · `/crl cd` · `/crl sync` · `/crl options` · `/crl version`

Prices come from the auction addon you already use: **Auctionator**, **TradeSkillMaster**, **Auctioneer**, **AHAtlas** or **Hammerprice** (pick which one goes first in the settings). None installed? Craftline still remembers vendor prices for mats whenever you open a merchant.

Open source (MIT): [GitHub](https://github.com/Drakner-chio/Craftline)
